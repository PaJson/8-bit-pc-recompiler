#!/bin/sh
# Wonder Boy in Monster World: Tools/sms/mw5_suite.sh <outdir> [scenario...]  |  compare <outdir> <old exe> [ini] [slug] [scenario...]
exec sh "$(dirname "$0")/scen_suite.sh" mw5 "$@"
