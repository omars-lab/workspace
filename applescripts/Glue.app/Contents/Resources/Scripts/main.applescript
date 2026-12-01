-- Source of main.scpt. Rebuild with `make build` in Contents/Resources.
-- Based off of these:
--     http://jones.kaist.edu/notebook/2012/09/creating-a-custom-url-scheme-via-applescript-and-python.html
--     https://apple.stackexchange.com/questions/293777/how-do-i-open-a-generic-url-from-applescript

on open location glueURL
	-- glue-run finds python3 itself (apps opened from Finder get a bare PATH) and exits non-zero
	-- on failure, which stops this handler before it opens an empty address.
	do shell script "mkdir -p ~/.glue"
	set newURL to do shell script "/Applications/Glue.app/Contents/Resources/Scripts/glue-run " & quoted form of glueURL & " 2>>~/.glue/resolution.err.log"
	do shell script "echo " & quoted form of glueURL & " " & quoted form of newURL & " >> ~/.glue/resolution.log"
	do shell script "open " & quoted form of newURL
end open location
