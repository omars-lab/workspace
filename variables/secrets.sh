# Files that must not be committed live in an iCloud folder, so every Mac gets them.
# Passwords and keys do not go here; they stay in LastPass.
export WORKSPACE_LOCAL_DIR="${WORKSPACE_LOCAL_DIR:-${HOME}/Library/Mobile Documents/com~apple~CloudDocs/CloudDesktop/data/workspace}"
# Personal settings that stay off the public repo (PERSONAL_EMAIL, ...).
[ -f "${WORKSPACE_LOCAL_DIR}/local.sh" ] && source "${WORKSPACE_LOCAL_DIR}/local.sh"

# OPENAI_API_KEY=$(lpass-get-note automation/chatgpt-apikey)
# lpass ls automation  | grep secrets.sh | egrep -o '\d+' | xargs -n 1 lpass show --notes
# lpass ls automation  | grep $(get_uniq_mac_id) | egrep -o '\d+' | xargs -n 1 lpass show --notes
