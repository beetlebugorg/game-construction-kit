/*
 * The text of the contributors of VICE for info.c. The build of VICE
 * writes it from vice.texi with a shell script; gamekit gives a short
 * one that points to the AUTHORS file of the VICE 3.10 release, so the
 * build needs no shell.
 *
 * Copyright (c) 2026 Jeremy Collins
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#ifndef GAMEKIT_VICE_INFOCONTRIB_H
#define GAMEKIT_VICE_INFOCONTRIB_H

const char info_contrib_text[] =
    "VICE 3.10 is the work of the VICE Team and its contributors.\n"
    "See the files AUTHORS and doc/vice.texi of the VICE 3.10 release.\n";

vice_team_t core_team[] = {
    { "1993-2025", "The VICE Team", "The VICE Team (AUTHORS of VICE 3.10)" },
    { NULL, NULL, NULL }
};

vice_team_t ex_team[] = {
    { NULL, NULL, NULL }
};

char *doc_team[] = {
    NULL
};

vice_trans_t trans_team[] = {
    { NULL, NULL, NULL, NULL }
};

#endif
