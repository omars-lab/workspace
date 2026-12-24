# Personal settings that stay off the public repo (PERSONAL_EMAIL, ...).
[ -f "${HOME}/.config/workspace/local.sh" ] && source "${HOME}/.config/workspace/local.sh"

# OPENAI_API_KEY=$(lpass-get-note automation/chatgpt-apikey)
# lpass ls automation  | grep secrets.sh | egrep -o '\d+' | xargs -n 1 lpass show --notes
# lpass ls automation  | grep $(get_uniq_mac_id) | egrep -o '\d+' | xargs -n 1 lpass show --notes
