# Repeat a saved calculation of the web calculator and compare the results. From the folder of the package:
#
#   julia --startup-file=no --project=web web/replay.jl FILE [--write=NEW.json]
#
# FILE is an archive (.zip), a record or a request (.json). It is read as data, and nothing in it is run.
# The request is calculated again. The report names every status, condition, convention, formula and
# number that differs. --write saves the new record under a new name.
#
# Exit code: 0 the results are reproduced, 1 something differs, 2 the file cannot be used,
# 3 the file holds a request without results to compare.
using DiffGeoJlEngine
exit(DiffGeoJlEngine.replay_command(ARGS))
