/* sdl3.c - the sdl3 resolute on SDL 3.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include <stdint.h>
#include <stdlib.h>

#include <vulkan/vulkan.h>
#include <SDL3/SDL.h>
#include <SDL3/SDL_vulkan.h>

#include "sdl3.h"

static SDL_Window *window;
static int quit;

int CTIL_N(sdl3_available)(void)
{
	return getenv("DISPLAY") != NULL || getenv("WAYLAND_DISPLAY") != NULL;
}

int CTIL_N(sdl3_open)(uint32_t width, uint32_t height)
{
	/* SIGTERM and SIGINT are the binary's (unix.c's stop_handlers), not an event to poll */
	SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");
	if (!SDL_Init(SDL_INIT_VIDEO)) {
		SDL_Log(CTIL_NAME ": SDL_Init: %s", SDL_GetError());
		return -1;
	}
	/* its title is the run's to write (sdl3_title), right after it opens */
	window = SDL_CreateWindow("", (int)width, (int)height, SDL_WINDOW_VULKAN | SDL_WINDOW_RESIZABLE);
	if (!window) {
		SDL_Log(CTIL_NAME ": SDL_CreateWindow: %s", SDL_GetError());
		return -1;
	}
	quit = 0;
	return 0;
}

void CTIL_N(sdl3_title)(const char *text)
{
	if (window && !SDL_SetWindowTitle(window, text))
		SDL_Log(CTIL_NAME ": SDL_SetWindowTitle(\"%s\"): %s", text, SDL_GetError());
}

const char *const *CTIL_N(sdl3_instance_extensions)(uint32_t *count)
{
	Uint32 n = 0;
	const char *const *e = SDL_Vulkan_GetInstanceExtensions(&n);
	*count = n;
	return e;
}

int CTIL_N(sdl3_surface)(VkInstance instance, VkSurfaceKHR *surface)
{
	if (!SDL_Vulkan_CreateSurface(window, instance, NULL, surface)) {
		SDL_Log(CTIL_NAME ": SDL_Vulkan_CreateSurface: %s", SDL_GetError());
		return -1;
	}
	return 0;
}

static SDL_Gamepad *gamepad;
static int input_ready;

static void handle(const SDL_Event *e)
{
	if (e->type == SDL_EVENT_QUIT || e->type == SDL_EVENT_WINDOW_CLOSE_REQUESTED)
		quit = 1;
	else if (e->type == SDL_EVENT_GAMEPAD_ADDED && !gamepad)
		gamepad = SDL_OpenGamepad(e->gdevice.which);
	else if (e->type == SDL_EVENT_GAMEPAD_REMOVED && gamepad &&
		 SDL_GetGamepadID(gamepad) == e->gdevice.which) {
		SDL_CloseGamepad(gamepad);
		gamepad = NULL;
	}
}

int CTIL_N(sdl3_poll)(void)
{
	SDL_Event e;
	while (SDL_PollEvent(&e))
		handle(&e);
	return quit;
}

/* ---- input: the keyboard (with a window) and the first gamepad, as pad 0 ---- */

/* CellPadData's digital bytes: digital1 in bits 0-7, digital2 in bits 8-15 */
enum { SELECT = 0x01, L3 = 0x02, R3 = 0x04, START = 0x08, UP = 0x10, RIGHT = 0x20, DOWN = 0x40, LEFT = 0x80,
       L2 = 0x100, R2 = 0x200, L1 = 0x400, R1 = 0x800, TRIANGLE = 0x1000, CIRCLE = 0x2000, CROSS = 0x4000,
       SQUARE = 0x8000 };

static const struct { SDL_Scancode key; unsigned bit; } keys[] = {
	{SDL_SCANCODE_UP, UP}, {SDL_SCANCODE_DOWN, DOWN}, {SDL_SCANCODE_LEFT, LEFT}, {SDL_SCANCODE_RIGHT, RIGHT},
	{SDL_SCANCODE_X, CROSS}, {SDL_SCANCODE_C, CIRCLE}, {SDL_SCANCODE_Z, SQUARE}, {SDL_SCANCODE_V, TRIANGLE},
	{SDL_SCANCODE_Q, L1}, {SDL_SCANCODE_E, R1}, {SDL_SCANCODE_1, L2}, {SDL_SCANCODE_3, R2},
	{SDL_SCANCODE_F, L3}, {SDL_SCANCODE_H, R3}, {SDL_SCANCODE_RETURN, START}, {SDL_SCANCODE_BACKSPACE, SELECT},
};

static const struct { SDL_GamepadButton b; unsigned bit; } buttons[] = {
	{SDL_GAMEPAD_BUTTON_DPAD_UP, UP}, {SDL_GAMEPAD_BUTTON_DPAD_DOWN, DOWN},
	{SDL_GAMEPAD_BUTTON_DPAD_LEFT, LEFT}, {SDL_GAMEPAD_BUTTON_DPAD_RIGHT, RIGHT},
	{SDL_GAMEPAD_BUTTON_SOUTH, CROSS}, {SDL_GAMEPAD_BUTTON_EAST, CIRCLE},
	{SDL_GAMEPAD_BUTTON_WEST, SQUARE}, {SDL_GAMEPAD_BUTTON_NORTH, TRIANGLE},
	{SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, L1}, {SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER, R1},
	{SDL_GAMEPAD_BUTTON_LEFT_STICK, L3}, {SDL_GAMEPAD_BUTTON_RIGHT_STICK, R3},
	{SDL_GAMEPAD_BUTTON_START, START}, {SDL_GAMEPAD_BUTTON_BACK, SELECT},
};

static int input_open(void)
{
	if (!input_ready) {
		input_ready = SDL_InitSubSystem(SDL_INIT_GAMEPAD) ? 1 : -1;
		if (input_ready > 0) {
			int n = 0;
			SDL_JoystickID *ids = SDL_GetGamepads(&n);
			if (ids && n > 0)
				gamepad = SDL_OpenGamepad(ids[0]);
			SDL_free(ids);
		}
	}
	return input_ready > 0;
}

/* a stick axis (-32768..32767) as a CellPadData byte, centred at 0x80 */
static unsigned axis_byte(int v) { return (unsigned)((v + 32768) >> 8) & 0xFF; }

/* one stick from four keys, when the gamepad's is centred */
static unsigned key_axis(const bool *k, SDL_Scancode minus, SDL_Scancode plus, unsigned pad)
{
	if (k[minus] && !k[plus])
		return 0x00;
	if (k[plus] && !k[minus])
		return 0xFF;
	return pad;
}

int CTIL_N(sdl3_pad)(uint32_t port, uint32_t *digital, uint32_t *axes)
{
	unsigned d = 0, rx = 0x80, ry = 0x80, lx = 0x80, ly = 0x80;
	const bool *k;
	size_t i;
	if (port != 0 || !input_open())
		return -1;
	SDL_PumpEvents();
	CTIL_N(sdl3_poll)();
	if (gamepad) {
		for (i = 0; i < sizeof buttons / sizeof buttons[0]; i++)
			if (SDL_GetGamepadButton(gamepad, buttons[i].b))
				d |= buttons[i].bit;
		if (SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_LEFT_TRIGGER) > 16384)
			d |= L2;
		if (SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_RIGHT_TRIGGER) > 16384)
			d |= R2;
		rx = axis_byte(SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_RIGHTX));
		ry = axis_byte(SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_RIGHTY));
		lx = axis_byte(SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_LEFTX));
		ly = axis_byte(SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_LEFTY));
	}
	if (window) {
		k = SDL_GetKeyboardState(NULL);
		for (i = 0; i < sizeof keys / sizeof keys[0]; i++)
			if (k[keys[i].key])
				d |= keys[i].bit;
		lx = key_axis(k, SDL_SCANCODE_A, SDL_SCANCODE_D, lx);
		ly = key_axis(k, SDL_SCANCODE_W, SDL_SCANCODE_S, ly);
		rx = key_axis(k, SDL_SCANCODE_J, SDL_SCANCODE_L, rx);
		ry = key_axis(k, SDL_SCANCODE_I, SDL_SCANCODE_K, ry);
	}
	*digital = d;
	*axes = rx << 24 | ry << 16 | lx << 8 | ly;
	return 0;
}

int CTIL_N(sdl3_pointer)(uint32_t panel, uint32_t *x, uint32_t *y)
{
	float fx = 0, fy = 0;
	int w = 0, h = 0;
	SDL_MouseButtonFlags b;
	if (!window || panel > 1)
		return -1;
	SDL_PumpEvents();
	b = SDL_GetMouseState(&fx, &fy);
	if (!(b & (panel ? SDL_BUTTON_RMASK : SDL_BUTTON_LMASK)) || SDL_GetMouseFocus() != window ||
	    !SDL_GetWindowSize(window, &w, &h) || w <= 0 || h <= 0)
		return -1;
	fx = fx < 0 ? 0 : fx > (float)w ? (float)w : fx;
	fy = fy < 0 ? 0 : fy > (float)h ? (float)h : fy;
	*x = (uint32_t)(fx / (float)w * 65535.0f + 0.5f);
	*y = (uint32_t)(fy / (float)h * 65535.0f + 0.5f);
	return 0;
}

void CTIL_N(sdl3_close)(void)
{
	if (window)
		SDL_DestroyWindow(window);
	window = NULL;
	SDL_Quit();
}

/* ---- audio ---- */

static SDL_AudioStream *audio;

int CTIL_N(sdl3_audio_open)(void)
{
	SDL_AudioSpec spec;
	if (audio)
		return 0;
	if (!SDL_InitSubSystem(SDL_INIT_AUDIO)) {
		SDL_Log(CTIL_NAME ": SDL audio: %s", SDL_GetError());
		return -1;
	}
	spec.format = SDL_AUDIO_S16LE;
	spec.channels = 2;
	spec.freq = 48000;
	audio = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, NULL, NULL);
	if (!audio) {
		SDL_Log(CTIL_NAME ": SDL_OpenAudioDeviceStream: %s", SDL_GetError());
		return -1;
	}
	SDL_ResumeAudioStreamDevice(audio);
	return 0;
}

void CTIL_N(sdl3_audio_push)(const void *frames, uint32_t n, uint32_t max_ms)
{
	/* 48000 frames of 4 bytes a second */
	if (!audio || SDL_GetAudioStreamQueued(audio) > (int)(max_ms * 192))
		return;
	SDL_PutAudioStreamData(audio, frames, (int)n);
}

void CTIL_N(sdl3_audio_close)(void)
{
	if (audio) {
		SDL_DestroyAudioStream(audio);
		audio = NULL;
		SDL_QuitSubSystem(SDL_INIT_AUDIO);
	}
}
