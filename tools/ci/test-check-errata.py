#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Self-tests for tools/ci/check-errata.py."""
import importlib.util
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('check_errata', HERE / 'check-errata.py')
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


def make_tree(base, *, extra_errata='', reader='(when-erratum-refused (m \'chip1 :rast) m)', doc_table=None):
    (base / 'src' / 'isa' / 'toy' / 'model').mkdir(parents=True, exist_ok=True)
    (base / 'src' / 'present').mkdir(parents=True, exist_ok=True)
    (base / 'docs').mkdir(parents=True, exist_ok=True)
    (base / 'src' / 'isa' / 'toy' / 'model' / 'chip1.lisp').write_text(
        '(defmodel chip1 :family toy :isa toy)\n', encoding='utf-8'
    )
    (base / 'src' / 'isa' / 'toy' / 'errata.lisp').write_text(
        '(deferrata toy-ban\n'
        '  :models (chip1)\n'
        '  :blame :untried\n'
        '  :worst :hung-card\n'
        '  :what "untried on chip1"\n'
        '  :source (:none "never tried on chip1")\n'
        '  :lifts (:run "toy_hw" :card "chip1")\n'
        '  :effect (:refuse :scope :rast :reason "not tried on chip1"))\n'
        + extra_errata,
        encoding='utf-8',
    )
    (base / 'src' / 'present' / 'toy.lisp').write_text(reader + '\n', encoding='utf-8')
    if doc_table is None:
        rows, _ = mod.collect_errata(base)
        doc_table = mod.render_markdown_table(rows)
    (base / 'docs' / 'errata.md').write_text(
        '# Errata\n\n<!-- errata -->\n\n' + doc_table + '\n<!-- /errata -->\n',
        encoding='utf-8',
    )


def main():
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)

        # 1. Clean tree passes
        t1 = root / 'clean'
        make_tree(t1)
        rows, errs = mod.check_repo(t1)
        assert len(rows) == 1 and not errs, f'expected clean pass, got {errs}'

        # 2. Unknown model rejected
        t2 = root / 'bad_model'
        make_tree(
            t2,
            extra_errata=(
                '(deferrata ghost-bug :models (no-such-chip) :blame :chip :worst :slow '
                ':what "slow" :source (:doc "[REF]") :effect (:price :key :k :cost 5))\n'
            ),
            reader='(when-erratum-refused (m \'chip1 :rast) m)\n(erratum-price \'no-such-chip :k)\n',
        )
        _, errs = mod.check_repo(t2)
        assert any("model 'no-such-chip' is not declared" in e for e in errs), f'expected unknown model error, got {errs}'

        # 3. Unread row rejected
        t3 = root / 'unread'
        make_tree(t3, reader='(defun noop () 0)')
        _, errs = mod.check_repo(t3)
        assert any('no code in src/ reads this row' in e for e in errs), f'expected unread error, got {errs}'

        # 4. :blame :ours without :issue and :refuse without :lifts rejected
        t4 = root / 'schema'
        make_tree(
            t4,
            extra_errata=(
                '(deferrata our-bug :models (chip1) :blame :ours :worst :wrong-result '
                ':what "bad" :source (:doc "[REF]") :effect (:refuse :scope :rast :reason "broken"))\n'
            ),
        )
        _, errs = mod.check_repo(t4)
        assert any(':blame :ours requires :issue' in e for e in errs), f'expected :issue error, got {errs}'
        assert any(':lifts is required' in e for e in errs), f'expected :lifts error, got {errs}'

        # 5. Stale docs/errata.md rejected, then --write repairs it
        t5 = root / 'stale_doc'
        make_tree(t5, doc_table='| stale |\n|---|\n')
        _, errs = mod.check_repo(t5, write_docs=False)
        assert any('out of date' in e for e in errs), f'expected stale doc error, got {errs}'
        _, errs = mod.check_repo(t5, write_docs=True)
        assert not errs, f'expected --write to repair doc, got {errs}'
        _, errs = mod.check_repo(t5, write_docs=False)
        assert not errs, f'expected clean pass after --write, got {errs}'

    print('OK: test-check-errata.py (5/5 cases)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
