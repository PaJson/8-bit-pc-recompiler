#!/bin/sh
# Wonder Boy III: Tools/sms/wb3_suite.sh <outdir> [scenario...]  |  compare <outdir> <old exe> [ini] [slug] [scenario...]
exec sh "$(dirname "$0")/scen_suite.sh" wb3 "$@"
