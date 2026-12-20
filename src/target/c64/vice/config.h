/*
 * The config.h of VICE 3.10 for the x64sc of gamekit: the facts that
 * `configure --enable-headlessui` finds on macOS and Linux, with no
 * sound driver of the system, no USB or hardware SID, and no MIDI. zlib
 * is the library of the system. gamekit gives the arch layer (arch.c) and the
 * sound device. build.zig compiles VICE with this file in place of the
 * one that configure writes; docs/dev/research/vice-embed.md has how it
 * was made. HAVE_NETWORK stays: the core of VICE needs it to build, and
 * its network play and remote monitor are off until a setting turns
 * them on, which gamekit never does.
 *
 * Copyright (c) 2026 Jeremy Collins
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#ifndef GAMEKIT_VICE_CONFIG_H
#define GAMEKIT_VICE_CONFIG_H

#define PACKAGE "vice"
#define PACKAGE_NAME "vice"
#define PACKAGE_STRING "vice 3.10"
#define PACKAGE_TARNAME "vice"
#define PACKAGE_VERSION "3.10"
#define PACKAGE_BUGREPORT ""
#define PACKAGE_URL ""
#define VERSION "3.10"
#define PREFIX "/usr/local"
#define CONFIGURE_FLAGS "gamekit: --enable-headlessui (build.zig)"

#define USE_HEADLESSUI 1
#define UNIX_COMPILE 1
#define USE_GCC 1
#define STDC_HEADERS 1
#define RETSIGTYPE void
#define SIZEOF_TIME_T 8
#define SIZEOF_UNSIGNED_INT 4
#define SIZEOF_UNSIGNED_LONG 8
#define SIZEOF_UNSIGNED_SHORT 2
#define TIME_T_IS_64BIT 1

#define HAVE_ZLIB 1
#define HAVE_RESID 1
#define HAVE_NEW_8580_FILTER 1
#define HAVE_LIGHTPEN 1
#define HAVE_MOUSE 1

#define HAVE_NETWORK 1
#define HAVE_ACCEPT 1
#define HAVE_BIND 1
#define HAVE_CONNECT 1
#define HAVE_GETHOSTBYNAME 1
#define HAVE_HTONL 1
#define HAVE_HTONS 1
#define HAVE_IN_ADDR_T 1
#define HAVE_LISTEN 1
#define HAVE_RECV 1
#define HAVE_SEND 1
#define HAVE_SOCKET 1
#define HAVE_SOCKLEN_T 1
#define HAVE_UNIX_DOMAIN_SOCKETS 1
#define HAVE_ARPA_INET_H 1
#define HAVE_NETDB_H 1
#define HAVE_NETINET_IN_H 1
#define HAVE_NETINET_TCP_H 1
#define HAVE_SYS_SOCKET_H 1

/* The folders of an installed VICE, where it looks for its ROMs when
   the API gives none (gamekit always gives them). */
#define VICE_DATADIR "/usr/local/share/vice"
#define VICE_DOCDIR "/usr/local/share/doc/vice"

#define HAVE_ATEXIT 1
#define HAVE_DIRNAME 1
#define HAVE_FSEEKO 1
#define HAVE_FTELLO 1
#define HAVE_GETCWD 1
#define HAVE_GETDTABLESIZE 1
#define HAVE_GETPWUID 1
#define HAVE_GETRLIMIT 1
#define HAVE_GETTIMEOFDAY 1
#define HAVE_LIBM 1
#define HAVE_MEMMOVE 1
#define HAVE_MKSTEMP 1
#define HAVE_NANOSLEEP 1
#define HAVE_OFF_T 1
#define HAVE_OFF_T_IN_SYS_TYPES 1
#define HAVE_RANDOM 1
#define HAVE_REWINDDIR 1
#define HAVE_SNPRINTF 1
#define HAVE_STRCASECMP 1
#define HAVE_STRDUP 1
#define HAVE_STRERROR 1
#define HAVE_STRNCASECMP 1
#define HAVE_STRTOK 1
#define HAVE_STRTOK_R 1
#define HAVE_STRTOUL 1
#define HAVE_SWAB 1
#define HAVE_U_SHORT 1
#define HAVE_VSNPRINTF 1
#define HAVE_FORK 1
#define HAVE_WORKING_FORK 1
#define HAVE_CXX11 1

#define HAVE_ALLOCA_H 1
#define HAVE_DIRENT_H 1
#define HAVE_ERRNO_H 1
#define HAVE_FCNTL_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_LIBGEN_H 1
#define HAVE_LIMITS_H 1
#define HAVE_MATH_H 1
#define HAVE_REGEX_H 1
#define HAVE_SIGNAL_H 1
#define HAVE_STDINT_H 1
#define HAVE_STDIO_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRINGS_H 1
#define HAVE_STRING_H 1
#define HAVE_SYS_IOCTL_H 1
#define HAVE_SYS_SELECT_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_TIME_T_IN_TIME_H 1
#define HAVE_TIME_T_IN_TYPES_H 1
#define HAVE_UNISTD_H 1
#define HAVE_WCHAR_H 1

#if defined(__APPLE__)
#define MACOS_COMPILE 1
#define HAVE_DECL_SYS_SIGLIST 1
#define HAVE_STPCPY 1
#define HAVE_STRLCPY 1
#define HAVE_SYS_DIRENT_H 1
#else
#define LINUX_COMPILE 1
#define HAVE_DECL_SYS_SIGLIST 0
#define HAVE_STPCPY 1
#endif

#endif
