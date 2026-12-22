# aider-gw

Use [Aider](https://aider.chat), the AI coding assistant, on any Windows PC through your AI gateway.
It always connects to the gateway's current address, even after the gateway restarts.

## Install

1. Download this repository: **Code → Download ZIP**, then unzip it. Or use
   `git clone <this repo's URL>`.
2. Double-click **`install.cmd`**.
3. When asked, enter:
   - **Neon connection string**: the read-only one (`postgresql://aider_reader:...`)
   - **Gateway API key**
   - **Instance name** and **model**: press Enter to keep the defaults

The installer installs Git (if missing), Aider and the `aider-gw` command, adds them to your PATH,
and checks that it can find the gateway. Running it again is safe: it updates everything.

## Use

Open a **new** terminal, then:

```cmd
cd C:\path\to\your\project
aider-gw
```

| Command | What it does |
|---|---|
| `aider-gw` | Start Aider in the current folder |
| `aider-gw app.py` | Start with files already added |
| `aider-gw --model anthropic/claude-opus-4-5` | Use the stronger model |
| `aider-gw --gw-url` | Show the gateway's current address |
| `aider-gw --gw-setup` | Change the credentials |

Inside Aider: `/add file` adds a file, `/undo` reverts the last change, `/exit` quits.

## If something goes wrong

- **"aider-gw is not recognized"**: open a new terminal. The PATH change only applies to new ones.
- **"The gateway ... does not answer"**: the gateway isn't running on the gateway PC. Start it there.
- **Requests are slow or cut off**: add only the files you need. Each request can take up to 5 minutes
  and 400,000 characters.

## For the gateway owner: the read-only database user

Create it once in the Neon SQL Editor. Don't create it in the Neon console: users made there get
admin rights.

```sql
CREATE ROLE aider_reader WITH LOGIN PASSWORD 'a-long-random-password';
GRANT USAGE ON SCHEMA public TO aider_reader;
GRANT SELECT ON gateway_tunnels TO aider_reader;
```

Its connection string is your normal one with `aider_reader` and its password in place of your user
and password.

The credentials are saved only on each PC, in `%USERPROFILE%\.aider-gw.json`. They are never part of
this repository.
