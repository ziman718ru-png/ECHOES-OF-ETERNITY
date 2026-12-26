# LegsAI Desktop

LegsAI is a Windows desktop AI chat client for OpenAI's Responses API, OpenAI-compatible chat-completions APIs, and local Ollama servers.

## What's included in v0.2.0
- Refreshed assistant instructions that emphasize accuracy, careful multi-step problem solving, explicit uncertainty, and continuity within each chat.
- Default model: `gpt-6.2-sol`, a reasoning model intended for everyday work.
- Official OpenAI endpoint uses the Responses API and `reasoning.effort`.
- Reasoning effort can be set to medium, high, or xhigh.
- Optional GPT-6.3 Astra preset for more demanding tasks. This model has higher API prices; check the provider's current pricing before using it.
- Compatible third-party endpoints use Chat Completions; if the provider rejects the `reasoning_effort` field, LegsAI retries without that optional field.
- Local Ollama preset remains available. It uses Chat Completions without sending a reasoning parameter.
- Multiple saved conversations, local history, and a responsive chat interface.
- API keys are stored via the Windows credential store, not in settings.json.

## Build the Windows executable

Python 3.11 is recommended.

```powershell
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python -m pip install pyinstaller
python -m py_compile app.py
python app.py --smoke-test
python -m PyInstaller --noconfirm --clean --onefile --windowed --name LegsAI --collect-all keyring --hidden-import keyring.backends.Windows app.py
```

The executable is created at `dist\LegsAI.exe`.

## Connect an API

1. Open LegsAI and select Settings.
2. Enter the endpoint supplied by your API provider (usually ending in `/v1`).
3. Enter a model identifier supported by that provider.
4. Enter an API key and save it.
5. Use “Check connection” before starting a chat.

An API key and API usage charges are separate from a ChatGPT subscription. LegsAI does not include an API key. Model and token prices can change; check the provider's pricing before using a paid model.

## Connect local Ollama

1. Install and start Ollama separately.
2. Download a model in Ollama, for example `qwen2.5:3b`.
3. In LegsAI Settings, choose “Use local Ollama”.
4. Confirm the model name matches the model installed locally, then check the connection.

Default local endpoint: `http://localhost:11434/v1`.

## Data and privacy

Chat history and non-secret settings are stored on the current Windows user account. API keys are stored via the operating system credential store when available. Messages are sent to the endpoint configured by the user. Local Ollama requests stay on the local machine when the endpoint points to localhost.
