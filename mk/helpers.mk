# Small make functions shared by the modules.

# A literal comma, for macro arguments and $(subst) (a bare "," would be
# taken as an argument separator)
COMMA := ,

# The line each recipe starts with, "DS: 12:34:56 <target file>": the same
# "DS:" time stamp docker/build.sh writes into its memory log, so the two can be
# lined up. $(@F) is the target's file name, as basename would print it. (Not
# named LOG: make passes a variable that is also in the environment, with the
# makefile's value, to every command, which would change a LOG it relies on.)
LOG_STEP = date +'DS: %H:%M:%S $(@F)'
