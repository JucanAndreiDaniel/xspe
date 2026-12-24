/* hzsend.h - a request sent and its reply read. hzsys.h includes it after the SVCs, which it makes.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#ifndef CTIL_HZSEND_H
#define CTIL_HZSEND_H

HZ_SVC(SendSyncRequest);
HZ_SVC(CloseHandle);

/* a result of the kit's own for a reply that is none: libnx's module and its InvalidCmifOutHeader [SWITCHBREW] */
#define HZ_RC_BAD_REPLY HZ_RC(345, 47)

/* the message M sent on SESSION -> the server's result, with the reply's parts in R */
static inline uint32_t hz_send(uint32_t session, uint32_t *m, struct hz_reply *r)
{
	uint32_t rc = hz_svc_SendSyncRequest(session), w1, off = 2, i, n;
	memset(r, 0, sizeof *r);
	if (rc)
		return rc;
	w1 = m[1];
	if (HZ_GET(SPECIAL, w1)) {
		uint32_t s = m[off++];
		if (HZ_GET(PID, s))
			off += 2;
		for (i = 0, n = HZ_GET(NCOPY, s); i < n; i++, off++)
			if (i < 8)
				r->copy[i] = m[off];
		for (i = 0, n = HZ_GET(NMOVE, s); i < n; i++, off++)
			if (i < 8)
				r->move[i] = m[off];
	}
	off += 2 * HZ_GET(NX, m[0]) + 3 * (HZ_GET(NA, m[0]) + HZ_GET(NB, m[0]));
	off = (off + 3u) & ~3u; /* the data begins on 16 bytes */
	if (off + 4 > HZ_MESSAGE_BYTES / 4 || m[off] != HZ_SFCO)
		return HZ_RC_BAD_REPLY;
	r->data = (const uint8_t *)(m + off + 4);
	return m[off + 2];
}

/* SESSION closed: the server told, then the handle let go */
static inline void hz_session_close(uint32_t session)
{
	uint32_t *m = hz_message();
	m[0] = HZ_PUT(TYPE, HZ_TYPE_CLOSE);
	hz_svc_SendSyncRequest(session);
	hz_svc_CloseHandle(session);
}

#endif
