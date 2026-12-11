WTS tool catalogs
=================
Each *.txt file in this folder teaches WTS about external tools (git, npm, docker ...): the popup then
lists their commands and options with a description, as you type.  Add or edit a file and open a NEW
terminal tab - no code change needed.  Plain ASCII, one entry per line, '|' separates the fields.
Lines starting with # and empty lines are ignored.  This README.txt itself is ignored.

FORMAT
------
tool NAME | description | flags
    Starts a tool.  Everything below belongs to it until the next 'tool' line.
    flags (optional, space separated):
      cmd           a CMD built-in (dir, copy ...): suggested only after "cmd /c" or "cmd /k",
                    or when the CmdCommandProvider is turned on
      alias=a,b     other names of the same tool (for example alias=k for kubectl)

cmd NAME | description | usage
    A command of the tool.  NAME can have several words ("remote add", "container ls").
    usage (optional) is shown in the description panel.  Write NAME exactly as typed.

opt -a, --all | description
    An option.  Written without indentation it applies to the whole tool (global option);
    written with leading spaces it belongs to the last 'cmd' line above it.
    Several spellings of one option go in one line, separated by commas.
    If an option takes a value, write it after the first name: opt -m, --message <msg> | ...
    Options starting with / (ipconfig /all) make the tool a "slash style" tool.

powershell.txt is special: no tool/cmd/opt lines, only
    CmdletName | one line description
It feeds the alias help ("ls is an alias of Get-ChildItem" + description).

RULES
-----
- Short descriptions (about 80 characters), plain English, ASCII only, no '|' inside the text.
- Only real commands and options.  Do not invent.
- Keep a tool in one file named after it (git.txt, docker.txt ...).
