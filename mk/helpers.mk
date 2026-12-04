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

# $(call stamp,<dir>,<value>): a file in <dir> whose name changes with <value>.
# A target that lists it as a prerequisite is rebuilt when <value> changes, for
# a value no input file carries (VERSION, a code, a credit). Give each value a
# <dir> of its own: making a stamp removes the older ones in its <dir>.
stamp = $1/$(call hash,'$(subst ','\'',$2)').stamp
%.stamp:
	mkdir -p $(@D)
	rm -f $(@D)/*.stamp
	touch $@

# $(call require,<VAR ...>) as a recipe line: stop with "<target>: VAR is not
# set" before the recipe runs, when a variable it needs is empty. It expands to
# nothing otherwise, and make skips the empty line.
require = $(foreach v,$1,$(if $(strip $($v)),,$(error $@: $v is not set (SUITE=$(SUITE)))))

# $(call style_files,styles/<dir>): <dir> and every file and directory in it, as
# prerequisites of what is built from a style: the theme zips (mk/styles.mk) and
# the Garmin maps (mk/garmin.mk). A directory alone would not do, as editing a
# file in place leaves the directory's time unchanged. The files under styles/
# are listed by one find and sorted, so that the order does not follow the file
# system's. Left out: hidden files (editor swap files and locks among them),
# editor backups (*~) and symlinks, which come and go while one edits; the
# hidden files tracked in the theme directories are empty .nomedia markers,
# which the recipes copy anyway. The empty rule below makes a listed file that
# is gone by the time make checks it (renamed away by an editor's save, a branch
# switch, or a name with a space, which make splits in two) rebuild what lists
# it, instead of stopping make. (No # in the find: make before 4.3 would read it
# as the start of a comment.)
STYLE_TREE := $(sort $(shell find styles \( -name '.*' -o -name '*~' \) -prune -o \( -type f -o -type d \) -print))
$(STYLE_TREE):
style_files = $(filter $1 $1/%,$(STYLE_TREE))

# $(call UPPER,text): text in upper case (a region's <REGION>_SUITES), in make
# itself, one letter at a time (upper_), without starting a shell per call.
UPPER = $(call upper_,$1,a b c d e f g h i j k l m n o p q r s t u v w x y z,A B C D E F G H I J K L M N O P Q R S T U V W X Y Z)
upper_ = $(if $2,$(call upper_,$(subst $(firstword $2),$(firstword $3),$1),$(wordlist 2,26,$2),$(wordlist 2,26,$3)),$1)
