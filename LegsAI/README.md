# LegsAI Desktop

LegsAI is a Windows desktop chat client for OpenAI-compatible chat-completions APIs and local Ollama servers.

## Features
- Dark desktop chat interface with conversation history.
- Multiple saved conversations; history is stored locally in the user's AppData folder.
- Asynchronous requests so the interface remains responsive while the model answers.
- Configurable API endpoint and model name.
- API key storage through the Windows credential store via keyring; the key is not written to settings.json.
- Local Ollama preset (the Ollama app and model must be installed separately).
- A connection test in Settings.

## Build the Windows executable

Python 3.11 is recommended.

```powershell
cd LegsAI
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python -m pip install pyinstaller
python -m PyInstaller --noconfirm --clean --onefile --windowed --name LegsAI app.py
```

The executable is created at `dist\LegsAI.exe`.

## Connect an API

1. Open LegsAI and select Settings.
2. Enter the endpoint supplied by your API provider (usually ending in `/v1`).
3. Enter the model identifier supported by that provider.
4. Enter the API key and save.
5. Use “Check connection” before starting a chat.

An API key and any provider charges are separate from ChatGPT subscriptions. Do not share your key with anyone. LegsAI does not include a key.

## Connect local Ollama

1. Install and start Ollama separately.
2. Download a model in Ollama, for example `qwen2.5:3b`.
3. In LegsAI Settings, choose “Use local Ollama”.
4. Confirm the model name matches the model installed locally, then check the connection.

Default local endpoint: `http://localhost:11434/v1`.

## Data and privacy

Chat history and non-secret settings are stored on the current Windows user account. API keys are stored via the operating system credential store when available. Messages are sent to the endpoint configured by the user. Local Ollama requests stay on the local machine when the endpoint points to localhost.


Windows build workflow: `.github/workflows/legsai-windows.yml` creates a `LegsAI-Windows` artifact on pushes to the `legsai-desktop` branch.
