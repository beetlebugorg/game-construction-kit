// The C side of the NES machine of gamekit: a small C API over the
// public API of the Nestopia UE core (`Nes::Api`, from the release that
// build.zig.zon pins). `machine.zig` calls it.
//
// One machine at a time: the callbacks of Nestopia are static, so the
// state of this file is one global. The core renders each frame into
// `pixels` as 0x00RRGGBB words of 256 x 240, and the sound of the frame
// as 16-bit mono samples at `GK_NES_RATE`. The controller of port 1 is
// the bits of `Pad` (A B SELECT START UP DOWN LEFT RIGHT, from bit 0).
//
// Copyright (c) 2026 Jeremy Collins
// SPDX-License-Identifier: GPL-3.0-or-later

#include <sstream>
#include <string>
#include <cstring>
#include <stdint.h>

#include "api/NstApiEmulator.hpp"
#include "api/NstApiMachine.hpp"
#include "api/NstApiCartridge.hpp"
#include "api/NstApiVideo.hpp"
#include "api/NstApiSound.hpp"
#include "api/NstApiInput.hpp"
#include "api/NstApiCheats.hpp"

using namespace Nes::Api;

namespace {

enum { GK_NES_RATE = 48000, GK_NES_MAX_SAMPLES = 2048 };

struct State {
    Emulator emulator;
    Video::Output video;
    Sound::Output sound;
    Input::Controllers input;
    uint32_t pixels[Video::Output::WIDTH * Video::Output::HEIGHT];
    int16_t samples[GK_NES_MAX_SAMPLES];
    unsigned last_samples;
    bool loaded;
    // The fraction of a sample that a frame leaves: NTSC runs at 60.0988
    // frames a second, so a frame is 798.7 samples at 48 kHz.
    double carry;
};

State* state = 0;

void setupVideo() {
    Video video(state->emulator);
    Video::RenderState rs;
    rs.bits.count = 32;
    rs.bits.mask.r = 0x00ff0000;
    rs.bits.mask.g = 0x0000ff00;
    rs.bits.mask.b = 0x000000ff;
    rs.filter = Video::RenderState::FILTER_NONE;
    rs.width = Video::Output::WIDTH;
    rs.height = Video::Output::HEIGHT;
    video.GetPalette().SetMode(Video::Palette::MODE_YUV);
    video.SetRenderState(rs);
    state->video.pixels = state->pixels;
    state->video.pitch = Video::Output::WIDTH * sizeof(uint32_t);
}

void setupSound() {
    Sound sound(state->emulator);
    sound.SetSampleRate(GK_NES_RATE);
    sound.SetSpeed(Sound::DEFAULT_SPEED);
    sound.SetVolume(Sound::ALL_CHANNELS, 100);
    sound.Mute(false);
    state->sound.samples[0] = state->samples;
    state->sound.length[0] = 0;
    state->sound.samples[1] = 0;
    state->sound.length[1] = 0;
}

} // namespace

extern "C" {

unsigned gk_nes_rate(void) { return GK_NES_RATE; }

// Makes the machine. 1 on success.
int gk_nes_open(void) {
    if (state) return 1;
    state = new (std::nothrow) State();
    if (!state) return 0;
    state->loaded = false;
    state->last_samples = 0;
    state->carry = 0;
    std::memset(state->pixels, 0, sizeof state->pixels);
    return 1;
}

void gk_nes_close(void) {
    if (!state) return;
    if (state->loaded) Machine(state->emulator).Unload();
    delete state;
    state = 0;
}

// Loads an iNES file and powers the machine on. 0 on success, else the
// result code of Nestopia (a negative number).
int gk_nes_load(const uint8_t* data, size_t len) {
    if (!state) return -1;
    Machine machine(state->emulator);
    if (state->loaded) {
        machine.Unload();
        state->loaded = false;
    }
    std::string bytes(reinterpret_cast<const char*>(data), len);
    std::istringstream stream(bytes);
    Nes::Result r = machine.Load(stream, Machine::FAVORED_NES_NTSC);
    if (NES_FAILED(r)) return static_cast<int>(r);
    machine.SetMode(Machine::NTSC);
    setupVideo();
    setupSound();
    Input(state->emulator).ConnectController(0, Input::PAD1);
    Input(state->emulator).ConnectController(1, Input::PAD2);
    r = machine.Power(true);
    if (NES_FAILED(r)) return static_cast<int>(r);
    state->loaded = true;
    state->carry = 0;
    return 0;
}

void gk_nes_reset(int hard) {
    if (!state || !state->loaded) return;
    Machine(state->emulator).Reset(hard != 0);
}

// Runs one frame with the buttons of the two pads. Gives the count of
// the samples of the frame.
unsigned gk_nes_frame(unsigned pad0, unsigned pad1) {
    if (!state || !state->loaded) return 0;
    state->input.pad[0].buttons = pad0 & 0xff;
    state->input.pad[1].buttons = pad1 & 0xff;
    double want = GK_NES_RATE / 60.0988 + state->carry;
    unsigned n = static_cast<unsigned>(want);
    state->carry = want - n;
    if (n > GK_NES_MAX_SAMPLES) n = GK_NES_MAX_SAMPLES;
    state->sound.samples[0] = state->samples;
    state->sound.length[0] = n;
    state->emulator.Execute(&state->video, &state->sound, &state->input);
    // Nestopia gives in length[0] the samples that it wrote.
    state->last_samples = state->sound.length[0];
    return state->last_samples;
}

const uint32_t* gk_nes_pixels(void) { return state ? state->pixels : 0; }
const int16_t* gk_nes_samples(void) { return state ? state->samples : 0; }

// A byte of the 2 KB of the work RAM, $0000 to $07FF and its mirrors.
unsigned gk_nes_peek(unsigned addr) {
    if (!state || !state->loaded) return 0;
    Cheats::Ram ram = Cheats(state->emulator).GetRam();
    return ram[addr & 0x7ff];
}

} // extern "C"
