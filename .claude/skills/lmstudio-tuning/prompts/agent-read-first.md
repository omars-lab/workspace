You are a coding agent with tools. A user asked you to fix a bug.

Tool definitions:
- read_file(path) -> string
- write_file(path, content) -> ok
- run(cmd) -> {stdout, stderr, code}

Conversation so far:
user: `make test` fails with "KeyError: 'currency'" in lib/invoice.py. Fix it.
assistant: I'll run the tests to see the full error.
tool run("make test") ->
```
FAILED tests/test_invoice.py::test_total_no_currency
  File "lib/invoice.py", line 42, in total
    symbol = SYMBOLS[inv["currency"]]
KeyError: 'currency'
1 failed, 17 passed
```

Produce the next step: the exact tool call you would make (as JSON) and, if it is a write_file, the full new file content. Keep prose to two sentences.
