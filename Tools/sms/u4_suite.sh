#!/bin/sh
# Ultima IV: Tools/sms/u4_suite.sh <outdir> [scenario...]  |  compare <outdir> <old exe> [ini] [slug] [scenario...]
exec sh "$(dirname "$0")/scen_suite.sh" u4 "$@"
