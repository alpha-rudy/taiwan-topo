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

# $(call hash,<shell words>): the first 12 hex digits of the SHA-256 of
# printf '%s\n' <shell words>, one word per line. Quote each word for the shell:
# $(call hash,"$(A)" "$(B)"). For file names that change with their inputs.
SHA256 := $(if $(shell command -v sha256sum 2>/dev/null),sha256sum,shasum -a 256)
hash = $(shell printf '%s\n' $1 | $(SHA256) | cut -c1-12)
