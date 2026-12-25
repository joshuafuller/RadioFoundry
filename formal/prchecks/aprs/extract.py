# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
import pathlib
import sys

root, out = map(pathlib.Path, sys.argv[1:3])
def function(path, name):
    source = (root / path).read_text()
    start = source.index('static void ' + name + '(')
    end = source.index('\n}\n', start) + 3
    return source[start:end]

(out / 'parser.inc').write_text(function('core/aprs/aprs_fmt.c', 'parse_message'))
(out / 'receiver.inc').write_text(function('core/aprs/aprs_ax25.c', 'message_in'))
