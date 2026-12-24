/* disphz.c - the horizon resolute's display: a layer of vi's, with the binder of its buffer queue. No picture goes to
 * it yet. SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Every request is <build>/gen/hzsys.h's, from src/os/horizon/service/vi.lisp and sm.lisp. The layer is a stray one
 * of vi:u, which needs no applet session. Whether a console shows a stray layer of a program that the homebrew loader
 * started is not verified (libnx makes a managed layer through am there, from memory).
 */
#include "horizon.h"
#include "hzsys.h"
#include "hzstart.h"

HZ_SVC(ConnectToNamedPort);
HZ_IPC(sm_register, "nn::sm::detail::IUserInterface", "RegisterClient");
HZ_IPC(sm_get_service, "nn::sm::detail::IUserInterface", "GetServiceHandle");
HZ_IPC(vi_display_service, "nn::visrv::sf::IApplicationRootService", "GetDisplayService");
HZ_IPC(vi_relay_service, "nn::visrv::sf::IApplicationDisplayService", "GetRelayService");
HZ_IPC(vi_open_display, "nn::visrv::sf::IApplicationDisplayService", "OpenDisplay");
HZ_IPC(vi_close_display, "nn::visrv::sf::IApplicationDisplayService", "CloseDisplay");
HZ_IPC(vi_create_layer, "nn::visrv::sf::IApplicationDisplayService", "CreateStrayLayer");
HZ_IPC(vi_destroy_layer, "nn::visrv::sf::IApplicationDisplayService", "DestroyStrayLayer");
HZ_CONST(vi-window-bytes);
HZ_CONST(vi-window-binder-at);

static uint32_t root_open(uint32_t *root)
{
	static const char sm_name[] = "sm:";
	/* a service's name is its 8 bytes */
	static const char vi_name[8] = "vi:u";
	uint32_t sm = 0;
	uint32_t rc = hz_svc_ConnectToNamedPort(&sm, (uintptr_t)sm_name);
	if (!rc)
		rc = hz_sm_register(sm);
	if (!rc)
		rc = hz_sm_get_service(sm, vi_name, root);
	if (sm)
		hz_session_close(sm);
	return rc;
}

uint32_t hz_layer_open(struct hz_layer *l)
{
	static const char display_name[0x40] = "Default";
	uint8_t window[HZ_VI_WINDOW_BYTES];
	int64_t size = 0;
	uint32_t rc;
	memset(l, 0, sizeof *l);
	rc = root_open(&l->root);
	if (!rc)
		rc = hz_vi_display_service(l->root, 0, &l->display_service);
	if (!rc)
		rc = hz_vi_relay_service(l->display_service, &l->relay);
	if (!rc)
		rc = hz_vi_open_display(l->display_service, display_name, &l->display);
	if (!rc)
		rc = hz_vi_create_layer(l->display_service, 0, l->display, window, sizeof window, &l->layer, &size);
	if (!rc && size < HZ_VI_WINDOW_BINDER_AT + 8)
		rc = HZ_RC_BAD_REPLY;
	if (!rc)
		memcpy(&l->binder, window + HZ_VI_WINDOW_BINDER_AT, 8);
	if (rc)
		hz_layer_close(l);
	return rc;
}

void hz_layer_close(struct hz_layer *l)
{
	if (l->binder)
		hz_vi_destroy_layer(l->display_service, l->layer);
	if (l->display_service && l->display)
		hz_vi_close_display(l->display_service, l->display);
	if (l->relay)
		hz_session_close(l->relay);
	if (l->display_service)
		hz_session_close(l->display_service);
	if (l->root)
		hz_session_close(l->root);
	memset(l, 0, sizeof *l);
}
