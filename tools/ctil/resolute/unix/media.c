/* media.c - the unix resolute's media layer (src/lib/media.lisp): encoded
 * audio packets to 16-bit PCM and pictures to pixels, with FFmpeg's
 * libavcodec and libswscale.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * A handle is a decoder with its state, kept from packet to packet; its
 * input grows to the largest packet or picture staged. Without
 * CTIL_HAVE_FFMPEG (a build with XSPE_WITH_FFMPEG off, and the lowered
 * tests) every open answers HOST-MEDIA-UNBUILT and nothing is decoded.
 */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "unix.h"

#define MEDIA_UNBUILT (-1)
#define MEDIA_UNKNOWN (-2)
#define MEDIA_FULL (-3)
#define MEDIA_INVALID (-4)
#define MEDIA_MAX 16
#define MEDIA_IN_MAX (64u << 20) /* a packet or picture of 64 MiB at most */

#ifdef CTIL_HAVE_FFMPEG
#include <libavcodec/avcodec.h>
#include <libavutil/channel_layout.h>
#include <libavutil/pixdesc.h>
#include <libavutil/samplefmt.h>
#include <libswscale/swscale.h>

static struct media {
	AVCodecContext *ctx;
	AVPacket *pkt;
	AVFrame *frame;
	uint8_t *in;      /* the staged input, AV_INPUT_BUFFER_PADDING_SIZE more */
	uint32_t in_size; /* what IN holds room for */
} media[MEDIA_MAX];

static struct media *media_get(uint32_t h)
{
	return h < MEDIA_MAX && media[h].ctx ? &media[h] : NULL;
}

/* room for N bytes of input -> 0, or -1 */
static int media_room(struct media *m, uint32_t n)
{
	uint8_t *p;
	uint32_t size = m->in_size ? m->in_size : 4096;
	if (n <= m->in_size)
		return 0;
	if (n > MEDIA_IN_MAX)
		return -1;
	while (size < n)
		size *= 2;
	p = realloc(m->in, (size_t)size + AV_INPUT_BUFFER_PADDING_SIZE);
	if (!p)
		return -1;
	m->in = p;
	m->in_size = size;
	return 0;
}

int32_t CTIL_N(host_media_open)(uint32_t codec)
{
	/* the fixed-point MP3 decoder: the 16-bit samples the consoles' codecs give */
	static const char *const names[] = {NULL, "mp3", "atrac3", "atrac3p", "mjpeg"};
	const AVCodec *c = codec < sizeof names / sizeof names[0] && names[codec]
		? avcodec_find_decoder_by_name(names[codec]) : NULL;
	uint32_t h;
	if (!c)
		return MEDIA_UNKNOWN;
	for (h = 0; h < MEDIA_MAX && media[h].ctx; h++)
		;
	if (h == MEDIA_MAX)
		return MEDIA_FULL;
	media[h].ctx = avcodec_alloc_context3(c);
	media[h].pkt = av_packet_alloc();
	media[h].frame = av_frame_alloc();
	if (!media[h].ctx || !media[h].pkt || !media[h].frame || avcodec_open2(media[h].ctx, c, NULL) < 0 ||
	    media_room(&media[h], 4096) < 0) {
		avcodec_free_context(&media[h].ctx);
		av_packet_free(&media[h].pkt);
		av_frame_free(&media[h].frame);
		free(media[h].in);
		media[h].in = NULL;
		media[h].in_size = 0;
		return MEDIA_UNKNOWN;
	}
	return (int32_t)h;
}

void CTIL_N(host_media_close)(uint32_t h)
{
	struct media *m = media_get(h);
	if (m) {
		avcodec_free_context(&m->ctx);
		av_packet_free(&m->pkt);
		av_frame_free(&m->frame);
		free(m->in);
		m->in = NULL;
		m->in_size = 0;
	}
}

void CTIL_N(host_media_put)(uint32_t h, uint32_t i, uint32_t b)
{
	struct media *m = media_get(h);
	if (m && i < MEDIA_IN_MAX && media_room(m, i + 1) == 0)
		m->in[i] = (uint8_t)b;
}

int32_t CTIL_N(host_media_input)(uint32_t h, uint32_t ea, uint32_t n)
{
	struct media *m = media_get(h);
	if (!m || n > ((uint64_t)1 << 32) - ea || media_room(m, n) < 0)
		return MEDIA_INVALID;
	memcpy(m->in, CTIL_N(mem) + ea, n);
	return (int32_t)n;
}

int32_t CTIL_N(host_media_decode)(uint32_t h, uint32_t n)
{
	struct media *m = media_get(h);
	int r;
	if (!m || n == 0 || n > m->in_size)
		return MEDIA_INVALID;
	memset(m->in + n, 0, AV_INPUT_BUFFER_PADDING_SIZE);
	m->pkt->data = m->in;
	m->pkt->size = (int)n;
	r = avcodec_send_packet(m->ctx, m->pkt);
	if (r < 0 && r != AVERROR(EAGAIN))
		return MEDIA_INVALID;
	av_frame_unref(m->frame);
	r = avcodec_receive_frame(m->ctx, m->frame);
	if (r == AVERROR(EAGAIN))
		return 0;
	if (r < 0)
		return MEDIA_INVALID;
	/* a picture is one: its size is in the frame */
	return m->ctx->codec_type == AVMEDIA_TYPE_VIDEO ? 1 : m->frame->nb_samples;
}

uint32_t CTIL_N(host_media_channels)(uint32_t h)
{
	struct media *m = media_get(h);
	return m && m->ctx->codec_type == AVMEDIA_TYPE_AUDIO && m->frame->nb_samples
		? (uint32_t)m->frame->ch_layout.nb_channels : 0;
}

static int32_t media_s16(float f)
{
	float s = f * 32768.0f;
	return s >= 32767.0f ? 32767 : s <= -32768.0f ? -32768 : (int32_t)s;
}

int32_t CTIL_N(host_media_sample)(uint32_t h, uint32_t ch, uint32_t i)
{
	struct media *m = media_get(h);
	AVFrame *f = m && m->ctx->codec_type == AVMEDIA_TYPE_AUDIO ? m->frame : NULL;
	int planar, chans;
	if (!f || i >= (uint32_t)f->nb_samples || ch >= (uint32_t)f->ch_layout.nb_channels)
		return 0;
	planar = av_sample_fmt_is_planar(f->format);
	chans = f->ch_layout.nb_channels;
	switch (f->format) {
	case AV_SAMPLE_FMT_S16P:
	case AV_SAMPLE_FMT_S16:
		return ((const int16_t *)f->extended_data[planar ? ch : 0])[planar ? i : i * chans + ch];
	case AV_SAMPLE_FMT_FLTP:
	case AV_SAMPLE_FMT_FLT:
		return media_s16(((const float *)f->extended_data[planar ? ch : 0])[planar ? i : i * chans + ch]);
	default:
		return 0;
	}
}

static AVFrame *media_picture(uint32_t h)
{
	struct media *m = media_get(h);
	return m && m->ctx->codec_type == AVMEDIA_TYPE_VIDEO && m->frame->data[0] ? m->frame : NULL;
}

uint32_t CTIL_N(host_media_width)(uint32_t h)
{
	AVFrame *f = media_picture(h);
	return f ? (uint32_t)f->width : 0;
}

uint32_t CTIL_N(host_media_height)(uint32_t h)
{
	AVFrame *f = media_picture(h);
	return f ? (uint32_t)f->height : 0;
}

/* the colour components the coded picture has (its alpha not counted), 0 for none */
uint32_t CTIL_N(host_media_components)(uint32_t h)
{
	AVFrame *f = media_picture(h);
	const AVPixFmtDescriptor *d = f ? av_pix_fmt_desc_get((enum AVPixelFormat)f->format) : NULL;
	return d ? (uint32_t)d->nb_components - ((d->flags & AV_PIX_FMT_FLAG_ALPHA) ? 1u : 0u) : 0;
}

/* the coded picture's colour model: 1 grey, 2 YCbCr, 3 RGB, 0 another or none (media.lisp's MEDIA-COLOR-) */
uint32_t CTIL_N(host_media_color)(uint32_t h)
{
	AVFrame *f = media_picture(h);
	const AVPixFmtDescriptor *d = f ? av_pix_fmt_desc_get((enum AVPixelFormat)f->format) : NULL;
	uint32_t n = CTIL_N(host_media_components)(h);
	if (!d)
		return 0;
	if (d->flags & AV_PIX_FMT_FLAG_RGB)
		return n == 3 ? 3 : 0;
	return n == 1 ? 1 : n == 3 ? 2 : 0;
}

int32_t CTIL_N(host_media_image)(uint32_t h, uint32_t ea, uint32_t pitch, uint32_t format)
{
	AVFrame *f = media_picture(h);
	enum AVPixelFormat to = format == 1 ? AV_PIX_FMT_ARGB : format == 2 ? AV_PIX_FMT_RGBA
			      : format == 3 ? AV_PIX_FMT_RGB24 : format == 4 ? AV_PIX_FMT_GRAY8 : AV_PIX_FMT_NONE, from;
	uint32_t bytes = format == 3 ? 3u : format == 4 ? 1u : 4u; /* a pixel's */
	struct SwsContext *sws;
	int full;
	uint8_t *dst[4] = {NULL, NULL, NULL, NULL};
	int dst_pitch[4] = {0, 0, 0, 0};
	int r;
	if (!f || f->width <= 0 || f->height <= 0 || to == AV_PIX_FMT_NONE || pitch < bytes * (uint32_t)f->width ||
	    (uint64_t)ea + (uint64_t)pitch * (uint64_t)(f->height - 1) + bytes * (uint64_t)f->width > ((uint64_t)1 << 32))
		return MEDIA_INVALID;
	/* libswscale converts the decoder's pixels (YUV for a JPEG) at the same size; a JPEG's full-range YUV is given
	 * as the plain format with its range, as libswscale wants it */
	from = f->format == AV_PIX_FMT_YUVJ420P ? AV_PIX_FMT_YUV420P
	     : f->format == AV_PIX_FMT_YUVJ422P ? AV_PIX_FMT_YUV422P
	     : f->format == AV_PIX_FMT_YUVJ444P ? AV_PIX_FMT_YUV444P
	     : f->format == AV_PIX_FMT_YUVJ440P ? AV_PIX_FMT_YUV440P
	     : f->format == AV_PIX_FMT_YUVJ411P ? AV_PIX_FMT_YUV411P : (enum AVPixelFormat)f->format;
	full = from != f->format || f->color_range == AVCOL_RANGE_JPEG;
	/* subsampled chroma interpolated, as libjpeg's upsampling does, not repeated */
	sws = sws_getContext(f->width, f->height, from, f->width, f->height, to,
			     SWS_BILINEAR | SWS_FULL_CHR_H_INT | SWS_ACCURATE_RND, NULL, NULL, NULL);
	if (!sws)
		return MEDIA_INVALID;
	if (full)
		sws_setColorspaceDetails(sws, sws_getCoefficients(SWS_CS_ITU601), 1, sws_getCoefficients(SWS_CS_ITU601), 1,
					 0, 1 << 16, 1 << 16);
	dst[0] = CTIL_N(mem) + ea;
	dst_pitch[0] = (int)pitch;
	r = sws_scale(sws, (const uint8_t *const *)f->data, f->linesize, 0, f->height, dst, dst_pitch);
	sws_freeContext(sws);
	return r == f->height ? 0 : MEDIA_INVALID;
}

#else

int32_t CTIL_N(host_media_open)(uint32_t codec)
{
	(void)codec;
	return MEDIA_UNBUILT;
}

void CTIL_N(host_media_close)(uint32_t h)
{
	(void)h;
}

void CTIL_N(host_media_put)(uint32_t h, uint32_t i, uint32_t b)
{
	(void)h;
	(void)i;
	(void)b;
}

int32_t CTIL_N(host_media_input)(uint32_t h, uint32_t ea, uint32_t n)
{
	(void)h;
	(void)ea;
	(void)n;
	return MEDIA_INVALID;
}

int32_t CTIL_N(host_media_decode)(uint32_t h, uint32_t n)
{
	(void)h;
	(void)n;
	return MEDIA_INVALID;
}

uint32_t CTIL_N(host_media_channels)(uint32_t h)
{
	(void)h;
	return 0;
}

int32_t CTIL_N(host_media_sample)(uint32_t h, uint32_t ch, uint32_t i)
{
	(void)h;
	(void)ch;
	(void)i;
	return 0;
}

uint32_t CTIL_N(host_media_width)(uint32_t h)
{
	(void)h;
	return 0;
}

uint32_t CTIL_N(host_media_height)(uint32_t h)
{
	(void)h;
	return 0;
}

uint32_t CTIL_N(host_media_components)(uint32_t h)
{
	(void)h;
	return 0;
}

uint32_t CTIL_N(host_media_color)(uint32_t h)
{
	(void)h;
	return 0;
}

int32_t CTIL_N(host_media_image)(uint32_t h, uint32_t ea, uint32_t pitch, uint32_t format)
{
	(void)h;
	(void)ea;
	(void)pitch;
	(void)format;
	return MEDIA_INVALID;
}

#endif
