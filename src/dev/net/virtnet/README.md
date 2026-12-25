<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# VirtIO Network Device (`src/dev/net/virtnet`)

Reusable description of the VirtIO Network Device (`virtio-net`, device ID 1),
package `:dev.net.virtnet`, layered over `:dev.bus.virtio` via `defvirtio`,
from the *OASIS Virtual I/O Device (VIRTIO) Version 1.2 Specification*,
Section 5.1 (`[VIRTIO12]`).

## Scope

- **Configuration space** (`defvirtio :config`): `mac` (6 bytes), `status`
  (`LINK_UP`, `ANNOUNCE`), `max_virtqueue_pairs`, and `mtu` (default 1500).
- **Feature bits**: declares Section 5.1.3 feature bits and negotiates `CSUM`,
  `GUEST_CSUM`, `MTU`, `MAC`, `MRG_RXBUF`, `STATUS`, `CTRL_VQ`, `CTRL_RX`,
  `CTRL_VLAN`, `GUEST_ANNOUNCE`, `MQ`, and `CTRL_MAC_ADDR` with their spec
  dependencies (`:needs`).
- **Virtqueues**: receiveq (`2*i`), transmitq (`2*i + 1`), and controlq
  (`2 * max_virtqueue_pairs`).
  - **TX**: parses 10-byte legacy or 12-byte modern/`MRG_RXBUF` `virtio_net_hdr`,
    completes partial 16-bit Internet checksum when `NEEDS_CSUM` is set, and
    delivers the Ethernet frame to `virtnet-tx-hook`.
  - **RX**: filters incoming frames by MAC/RX flags, writes `virtio_net_hdr`
    (with multi-buffer scatter when `MRG_RXBUF` is negotiated), and stages one
    frame internally when the RX ring is temporarily empty.
  - **Control VQ**: handles `CTRL_RX`, `CTRL_MAC` (`ADDR_SET` / `TABLE_SET`),
    `CTRL_VLAN` (`ADD` / `DEL`), `CTRL_ANNOUNCE` (`ACK`), and `CTRL_MQ`
    (`VQ_PAIRS_SET`).
