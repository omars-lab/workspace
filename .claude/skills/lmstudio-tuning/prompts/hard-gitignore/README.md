# ignore.py

Write `ignored(patterns, path, is_dir=False)` in `ignore.py`. It answers whether git would ignore `path`.

- `patterns` is the text of one `.gitignore` file at the top of the repository, as a list of lines.
- `path` is relative to the top of the repository, uses `/`, and never starts with `/`.
- `is_dir` says whether the path itself is a folder. Every parent of the path is a folder.
- Follow git's documented rules in full: comments and blank lines, trailing spaces, backslash escapes,
  `!` to re-include, leading, middle and trailing `/`, `*`, `?`, `[...]`, and `**`.
- The last matching pattern decides. A file cannot be re-included when one of its parent folders is ignored.

Use only Python's standard library, and do not call git. `tests/test_ignore.py` covers the basics; your
work is also checked against git itself on cases you cannot see.
