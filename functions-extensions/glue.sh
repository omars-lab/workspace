# The Glue app and its shell helper moved to their own repo (glue) on 2026-12-23.
# This file loads the helper from there, so `glue-links` (and `g`, `pbcopy-glue-link`, which use
# it) keep working. If that repo is not on this machine, `glue-links` says where it went.
_glue_helper="${HOME}/workplace/git/glue/legacy/glue.sh"
if [ -f "${_glue_helper}" ]; then
    source "${_glue_helper}"
else
    function glue-links() {
        echo "glue-links: the Glue helper moved to the glue repo; expected ${_glue_helper}" >&2
        return 1
    }
fi
