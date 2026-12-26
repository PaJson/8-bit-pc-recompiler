#!/bin/sh
# Wonder Boy in Monster Land: Tools/sms/ml_suite.sh <outdir> [scenario...]  |  compare <outdir> <old exe> [ini] [slug] [scenario...]
exec sh "$(dirname "$0")/scen_suite.sh" ml "$@"
