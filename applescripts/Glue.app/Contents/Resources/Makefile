edit:
	open -a "Script Editor" "../../../Glue.app"

# Compile main.applescript into main.scpt and re-sign the app (ad hoc), since changing a
# file inside the bundle breaks its old signature.
build:
	osacompile -o Scripts/main.scpt Scripts/main.applescript
	codesign --force --deep --sign - "../../../Glue.app"

# Resolve one link without opening it: make check URL=glue://initiatives/x
check:
	Scripts/glue-run "$(URL)"

autogenerate-habits:
	ls -1 /Users/omareid/Workspace/git/blueprints/habits/ \
		| xargs -I __ jq -n --arg habit __ \
			'{} | {key: ($$habit|gsub("habit-";"")|gsub(".md";"")), value: "vscode://file/Users/omareid/Workspace/git/blueprints/habits/\($$habit)"}' | jq -s from_entries > Scripts/glue.habits.json
