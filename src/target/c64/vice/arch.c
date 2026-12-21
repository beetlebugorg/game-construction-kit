/*
 * The arch layer of VICE for gamekit, and the C API of the C64 machine.
 *
 * VICE runs its machine in `maincpu_mainloop`, which never returns. So
 * x64sc runs on a thread of its own (`main_program` with the arguments
 * of gamekit), and the hooks of the arch layer stop it at the end of
 * each frame: `vsyncarch_postsync` waits until `gk_c64_frame` allows one
 * more frame. The thread of the window and the machine thread never run
 * at the same time, so the API reads the RAM and the picture with no
 * lock of VICE.
 *
 * These files of VICE are not built, and this file takes their place:
 * src/arch/headless/main.c, video.c, and vsyncarch.c, and
 * src/arch/shared/sounddrv/sounddummy.c, the three files
 * src/arch/shared/archdep_create_user_*_dir.c, archdep_open_default_log_file.c, and the one function of
 * src/arch/shared/macOS-util.m that x64sc calls. The functions keep the names
 * and the signatures of the headers of VICE.
 *
 *   video:  `video_canvas_refresh` renders the changed part of the draw
 *           buffer into a picture of 32-bit pixels (`video_canvas_render`
 *           with the physical colors of the palette).
 *   sound:  the device "dummy" of this file is the timing source, so
 *           VICE never sleeps for the speed; its `write` keeps the
 *           samples of the frame (mono, 16 bits).
 *   input:  `vsyncarch_presync` sets the joystick of port 2 and runs a
 *           load or a reset that the API asked for, on the machine thread.
 *
 * The ROMs are the files that the API gets (one folder of the person);
 * no ROM is in gamekit. VICE calls exit() on some errors, so the API
 * checks the sizes of the ROMs first.
 *
 * Copyright (c) 2026 Jeremy Collins
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "vice.h"

#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "autostart.h"
#include "c64rom.h"
#include "cmdline.h"
#include "joyport.h"
#include "joystick.h"
#include "machine.h"
#include "main.h"
#include "mem.h"
#include "palette.h"
#include "resources.h"
#include "sound.h"
#include "video.h"
#include "videoarch.h"
#include "vsyncapi.h"

#define GK_MAX_W 512
#define GK_MAX_H 320
#define GK_MAX_SAMPLES 8192

static pthread_mutex_t gk_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t gk_cv = PTHREAD_COND_INITIALIZER;
static pthread_t gk_thread;
static int gk_started;
static int gk_failed;
static unsigned long gk_allowed;
static unsigned long gk_done;

static uint32_t gk_pixels[GK_MAX_W * GK_MAX_H];
static int gk_width;
static int gk_height;
static int16_t gk_samples[GK_MAX_SAMPLES];
static int gk_nsamples;
static int gk_rate = 48000;

static uint16_t gk_joy;
static char gk_load[4096];
static char gk_tmp[64];
static int gk_reset = -1;

/* ---- main.c of the headless UI ---- */

void main_exit(void)
{
}

/* ---- video.c of the headless UI ---- */

int video_arch_get_active_chip(void)
{
    return VIDEO_CHIP_VICII;
}

void video_arch_canvas_init(struct video_canvas_s *canvas)
{
    (void)canvas;
}

int video_arch_cmdline_options_init(void)
{
    return 0;
}

int video_arch_resources_init(void)
{
    return 0;
}

void video_arch_resources_shutdown(void)
{
}

/* The canvas takes the size of the visible screen of the VIC-II. */
char video_canvas_can_resize(video_canvas_t *canvas)
{
    (void)canvas;
    return 1;
}

video_canvas_t *video_canvas_create(video_canvas_t *canvas, unsigned int *width, unsigned int *height, int mapped)
{
    (void)width;
    (void)height;
    (void)mapped;
    canvas->created = 1;
    return canvas;
}

void video_canvas_destroy(struct video_canvas_s *canvas)
{
    (void)canvas;
}

void video_canvas_refresh(struct video_canvas_s *canvas, unsigned int xs, unsigned int ys,
                          unsigned int xi, unsigned int yi, unsigned int w, unsigned int h)
{
    int pw = (int)canvas->draw_buffer->canvas_physical_width;
    int ph = (int)canvas->draw_buffer->canvas_physical_height;
    if (pw <= 0 || ph <= 0 || pw > GK_MAX_W || ph > GK_MAX_H || canvas->palette == NULL) {
        return;
    }
    if ((int)(xi + w) > pw) {
        w = (unsigned int)pw - xi;
    }
    if ((int)(yi + h) > ph) {
        h = (unsigned int)ph - yi;
    }
    gk_width = pw;
    gk_height = ph;
    video_canvas_render(canvas, (uint8_t *)gk_pixels, (int)w, (int)h, (int)xs, (int)ys,
                        (int)xi, (int)yi, pw * 4);
}

void video_canvas_resize(struct video_canvas_s *canvas, char resize_canvas)
{
    (void)canvas;
    (void)resize_canvas;
}

/* A pixel is a word 0xAARRGGBB, as the Machine API of gamekit wants. */
int video_canvas_set_palette(struct video_canvas_s *canvas, struct palette_s *palette)
{
    unsigned int i;
    video_render_color_tables_t *tables = &canvas->videoconfig->color_tables;
    canvas->palette = palette;
    if (palette == NULL) {
        return 0;
    }
    for (i = 0; i < palette->num_entries; i++) {
        palette_entry_t c = palette->entries[i];
        uint32_t code = ((uint32_t)c.red << 16) | ((uint32_t)c.green << 8) | (uint32_t)c.blue | (0xffu << 24);
        video_render_setphysicalcolor(canvas->videoconfig, (int)i, code, 32);
    }
    for (i = 0; i < 256; i++) {
        video_render_setrawrgb(tables, i, i << 16, i << 8, i);
    }
    video_render_setrawalpha(tables, 0xffu << 24);
    video_render_initraw(canvas->videoconfig);
    return 0;
}

int video_init(void)
{
    return 0;
}

void video_shutdown(void)
{
}

/* ---- vsyncarch.c of the headless UI ---- */

void vsyncarch_presync(void)
{
    char path[sizeof gk_load];
    int reset;
    pthread_mutex_lock(&gk_mu);
    joystick_set_value_absolute(JOYPORT_2, gk_joy);
    memcpy(path, gk_load, sizeof path);
    gk_load[0] = 0;
    reset = gk_reset;
    gk_reset = -1;
    pthread_mutex_unlock(&gk_mu);
    if (reset >= 0) {
        machine_trigger_reset(reset ? MACHINE_RESET_MODE_POWER_CYCLE : MACHINE_RESET_MODE_RESET_CPU);
        /* joystick_set_value_absolute latches a new value with an alarm
           of the machine (joystick_process_latch), and the reset drops
           the alarm: the C64 then kept the old value, as a held right
           of the last game. joystick_clear_all latches 0 at once. */
        joystick_clear_all();
    }
    if (path[0]) {
        autostart_autodetect(path, NULL, 0, AUTOSTART_MODE_RUN);
    }
}

/* The end of a frame: wait until the API allows the next one. */
void vsyncarch_postsync(void)
{
    pthread_mutex_lock(&gk_mu);
    gk_done++;
    pthread_cond_broadcast(&gk_cv);
    while (gk_allowed <= gk_done) {
        pthread_cond_wait(&gk_cv, &gk_mu);
    }
    pthread_mutex_unlock(&gk_mu);
}

void vsyncarch_advance_frame(void)
{
}

/* ---- sounddummy.c: the sound device of gamekit ---- */

static int gk_sound_init(const char *param, int *speed, int *fragsize, int *fragnr, int *channels)
{
    (void)param;
    (void)fragsize;
    (void)fragnr;
    *channels = 1;
    gk_rate = *speed;
    return 0;
}

static int gk_sound_write(int16_t *pbuf, size_t nr)
{
    size_t room = (size_t)(GK_MAX_SAMPLES - gk_nsamples);
    if (nr > room) {
        nr = room;
    }
    memcpy(gk_samples + gk_nsamples, pbuf, nr * sizeof(int16_t));
    gk_nsamples += (int)nr;
    return 0;
}

static const sound_device_t gk_sound_device = {
    "dummy",
    gk_sound_init,
    gk_sound_write,
    NULL,
    NULL,
    NULL,
    NULL,
    NULL,
    NULL,
    0,
    1,
    true
};

int sound_init_dummy_device(void)
{
    return sound_register_device(&gk_sound_device);
}

/* ---- the folders of VICE in the home folder ---- */

/* gamekit gives VICE every file that it reads, and turns off its log
   file, so VICE makes no folder of its own in the home folder. */
void archdep_create_user_cache_dir(void)
{
}

void archdep_create_user_config_dir(void)
{
}

void archdep_create_user_state_dir(void)
{
}

/* No log file: VICE logs to stdout until the options turn the log off. */
FILE *archdep_open_default_log_file(void)
{
    return NULL;
}

/* ---- macOS-util.m: the priority of the thread of VICE ---- */

#ifdef MACOS_COMPILE
/* gamekit paces the machine thread itself: no change of priority. */
void vice_macos_set_vice_thread_priority(bool warp_enabled)
{
    (void)warp_enabled;
}
#endif

/* ---- the C API of gamekit (src/target/c64/machine.zig) ---- */

static char *gk_argv[32];
static int gk_argc;

static void *gk_main(void *arg)
{
    (void)arg;
    /* main_program does not return while the machine runs: any return
       ends the machine, so the waits of gk_wait end too. */
    (void)main_program(gk_argc, gk_argv);
    pthread_mutex_lock(&gk_mu);
    gk_failed = 1;
    pthread_cond_broadcast(&gk_cv);
    pthread_mutex_unlock(&gk_mu);
    return NULL;
}

static int gk_file_size(const char *path)
{
    struct stat st;
    if (stat(path, &st) != 0) {
        return -1;
    }
    return (int)st.st_size;
}

static char *gk_dup(const char *s)
{
    size_t n = strlen(s) + 1;
    char *d = malloc(n);
    if (d != NULL) {
        memcpy(d, s, n);
    }
    return d;
}

/* Waits for the frame count `n`. Gives 0, or -1 when VICE failed. */
static int gk_wait(unsigned long n)
{
    int r = 0;
    pthread_mutex_lock(&gk_mu);
    while (gk_done < n && !gk_failed) {
        pthread_cond_wait(&gk_cv, &gk_mu);
    }
    if (gk_failed) {
        r = -1;
    }
    pthread_mutex_unlock(&gk_mu);
    return r;
}

/*
 * The folder of the system files of VICE: a new temp folder with a
 * folder C64 of links to the three ROMs. VICE looks for a ROM at
 * FOLDER/C64/NAME, and after it reads the KERNAL it loads it again by
 * the name of its revision, so the KERNAL has a link for each name of
 * c64rom.h. Gives the folder, or NULL.
 */
static char gk_sysdir[64];

static int gk_link(const char *target, const char *name)
{
    char path[128];
    char *real = realpath(target, NULL);
    int r;
    if (real == NULL) {
        return -1;
    }
    snprintf(path, sizeof path, "%s/C64/%s", gk_sysdir, name);
    unlink(path);
    r = symlink(real, path);
    free(real);
    return r;
}

static const char *gk_romdir(const char *kernal, const char *basic, const char *chargen)
{
    static const char *const names[] = {
        C64_KERNAL_REV1_NAME, C64_KERNAL_REV2_NAME, C64_KERNAL_REV3_NAME, C64_KERNAL_JAP_NAME,
        C64_KERNAL_SX64_NAME, C64_KERNAL_GS64_NAME, C64_KERNAL_4064_NAME,
    };
    char sub[96];
    size_t i;
    if (gk_sysdir[0] == 0) {
        strcpy(gk_sysdir, "/tmp/gamekit-vice-XXXXXX");
        if (mkdtemp(gk_sysdir) == NULL) {
            gk_sysdir[0] = 0;
            return NULL;
        }
        snprintf(sub, sizeof sub, "%s/C64", gk_sysdir);
        if (mkdir(sub, 0700) != 0) {
            /* The next open makes a new folder. */
            rmdir(gk_sysdir);
            gk_sysdir[0] = 0;
            return NULL;
        }
    }
    for (i = 0; i < sizeof names / sizeof names[0]; i++) {
        if (gk_link(kernal, names[i]) != 0) {
            return NULL;
        }
    }
    if (gk_link(basic, C64_BASIC_NAME) != 0 || gk_link(chargen, C64_CHARGEN_NAME) != 0) {
        return NULL;
    }
    return gk_sysdir;
}

/*
 * Starts x64sc with the three ROMs of the C64. Gives 0; -1 for a ROM of
 * a wrong size; -2 when VICE did not start. A second call resets the
 * machine of the first one (VICE keeps one machine in its globals).
 */
int gk_c64_open(const char *kernal, const char *basic, const char *chargen, int rate)
{
    pthread_attr_t attr;
    char num[16];
    const char *dir;
    if (gk_file_size(kernal) != 8192 || gk_file_size(basic) != 8192 || gk_file_size(chargen) != 4096) {
        return -1;
    }
    dir = gk_romdir(kernal, basic, chargen);
    if (dir == NULL) {
        return -2;
    }
    if (gk_started) {
        pthread_mutex_lock(&gk_mu);
        gk_reset = 1;
        gk_load[0] = 0;
        gk_joy = 0;
        pthread_mutex_unlock(&gk_mu);
        return gk_failed ? -2 : 0;
    }
    snprintf(num, sizeof num, "%d", rate);
    gk_argc = 0;
    gk_argv[gk_argc++] = gk_dup("x64sc");
    gk_argv[gk_argc++] = gk_dup("-default");
    gk_argv[gk_argc++] = gk_dup("-silent");
    /* No log: VICE writes its log to a file in the home folder, and its
       log to stdout reads freed text when stdout is not a terminal. */
    gk_argv[gk_argc++] = gk_dup("+logtofile");
    gk_argv[gk_argc++] = gk_dup("+logtostdout");
    /* The folder of the links is the search path of VICE for its system
       files. */
    gk_argv[gk_argc++] = gk_dup("-directory");
    gk_argv[gk_argc++] = gk_dup(dir);
    gk_argv[gk_argc++] = gk_dup("-sounddev");
    gk_argv[gk_argc++] = gk_dup("dummy");
    gk_argv[gk_argc++] = gk_dup("-soundrate");
    gk_argv[gk_argc++] = gk_dup(num);
    gk_argv[gk_argc++] = gk_dup("-kernal");
    gk_argv[gk_argc++] = gk_dup(kernal);
    gk_argv[gk_argc++] = gk_dup("-basic");
    gk_argv[gk_argc++] = gk_dup(basic);
    gk_argv[gk_argc++] = gk_dup("-chargen");
    gk_argv[gk_argc++] = gk_dup(chargen);
    /* A program goes into the RAM: no disk drive and no drive ROM. */
    /* One pixel of the picture for each pixel of the VIC-II: 384 x 272
       with the normal borders. */
    gk_argv[gk_argc++] = gk_dup("+VICIIdsize");
    gk_argv[gk_argc++] = gk_dup("-autostartprgmode");
    gk_argv[gk_argc++] = gk_dup("1");
    gk_argv[gk_argc++] = gk_dup("-drive8type");
    gk_argv[gk_argc++] = gk_dup("0");
    gk_argv[gk_argc] = NULL;
    gk_started = 1;
    gk_allowed = 1;
    gk_done = 0;
    pthread_attr_init(&attr);
    pthread_attr_setstacksize(&attr, 8 * 1024 * 1024);
    if (pthread_create(&gk_thread, &attr, gk_main, NULL) != 0) {
        gk_failed = 1;
        return -2;
    }
    pthread_detach(gk_thread);
    /* The first frame: VICE is up. */
    return gk_wait(1) == 0 ? 0 : -2;
}

/* Runs one frame with the joystick of port 2 (bits: up 1, down 2,
   left 4, right 8, fire 16). */
int gk_c64_frame(int joy)
{
    unsigned long want;
    pthread_mutex_lock(&gk_mu);
    if (gk_failed) {
        pthread_mutex_unlock(&gk_mu);
        return -1;
    }
    gk_joy = (uint16_t)joy;
    gk_nsamples = 0;
    gk_allowed++;
    want = gk_allowed;
    pthread_cond_broadcast(&gk_cv);
    pthread_mutex_unlock(&gk_mu);
    return gk_wait(want);
}

/* The last program file goes away when the process ends. */
static int gk_tmp_hook;

static void gk_tmp_remove(void)
{
    if (gk_tmp[0]) {
        unlink(gk_tmp);
    }
}

/* Loads the bytes of a program file (.prg: the load address, then the
   bytes) at the next frame and runs it. The bytes go to a temp file,
   which the autostart of VICE reads. */
int gk_c64_load(const uint8_t *data, size_t len)
{
    char path[] = "/tmp/gamekit-c64-XXXXXX.prg";
    int fd;
    FILE *f;
    if (len < 3 || len > 65536 + 2) {
        return -1;
    }
    fd = mkstemps(path, 4);
    if (fd < 0) {
        return -1;
    }
    f = fdopen(fd, "wb");
    if (f == NULL || fwrite(data, 1, len, f) != len) {
        if (f != NULL) {
            fclose(f);
        }
        return -1;
    }
    fclose(f);
    if (!gk_tmp_hook) {
        atexit(gk_tmp_remove);
        gk_tmp_hook = 1;
    }
    /* The file of the last load: its autostart is over. */
    if (gk_tmp[0]) {
        unlink(gk_tmp);
    }
    strcpy(gk_tmp, path);
    pthread_mutex_lock(&gk_mu);
    strcpy(gk_load, path);
    pthread_mutex_unlock(&gk_mu);
    return 0;
}

void gk_c64_reset(int hard)
{
    pthread_mutex_lock(&gk_mu);
    gk_reset = hard ? 1 : 0;
    pthread_mutex_unlock(&gk_mu);
}

const uint32_t *gk_c64_pixels(int *width, int *height)
{
    *width = gk_width;
    *height = gk_height;
    return gk_pixels;
}

const int16_t *gk_c64_samples(int *count)
{
    *count = gk_nsamples;
    return gk_samples;
}

int gk_c64_rate(void)
{
    return gk_rate;
}

/* A byte of the memory as the CPU sees it, with no side effect. */
int gk_c64_peek(int addr)
{
    return mem_bank_peek(0, (uint16_t)addr, NULL);
}
