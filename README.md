# aider-gw

Use [Aider](https://aider.chat), the AI coding assistant, on any Windows PC through your AI gateway.
It always connects to the gateway's current address, even after the gateway restarts.

## Install

Paste this one line into **PowerShell** and press Enter:

```powershell
irm https://raw.githubusercontent.com/anastoyou/aider-gw/main/install.ps1 | iex
```

Or in **cmd**:

```cmd
powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/anastoyou/aider-gw/main/install.ps1 | iex"
```

That's all: no download, no questions. It installs Git (if missing), Aider and the `aider-gw`
command, adds them to your PATH, and checks that it can find the gateway. Run the same line again to
update.

## Use

In the same terminal, or any new one:

```cmd
cd C:\path\to\your\project
aider-gw
```

Pick a model from the menu. Press Enter to use the one you picked last time.

```
Choose a model:
  1) Opus    strongest, slower
  2) Sonnet  balanced
  3) Haiku   fastest
Model [2]:
```

| Command | What it does |
|---|---|
| `aider-gw` | Choose a model and start Aider in the current folder |
| `aider-gw app.py` | Start with files already added |
| `aider-gw --model anthropic/claude-opus-4-5` | Skip the menu |
| `aider-gw --gw-url` | Show the gateway's current address |

Inside Aider: `/add file` adds a file, `/undo` reverts the last change, `/exit` quits.

## If something goes wrong

- **"aider-gw is not recognized"**: open a new terminal. The PATH change only applies to new ones.
- **"The gateway ... does not answer"**: the gateway isn't running on the gateway PC. Start it there.
- **Requests are slow or cut off**: add only the files you need. Each request can take up to 5 minutes
  and 400,000 characters.
