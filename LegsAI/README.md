# LegsAI Desktop 0.3.0

LegsAI is a Windows desktop AI chat client for OpenAI's Responses API, OpenAI-compatible chat-completions APIs, and local Ollama servers.

## What's new in 0.3.0
- Dedicated **Programmer Mode** with a detailed software-engineering and game-development instruction profile.
- Stronger coding workflow: inspect the existing project and error logs, identify root causes, preserve architecture, write complete changes, include edge cases and regression tests, and never claim an unrun test passed.
- Focused support instructions for Python, C#, C++, GDScript, JavaScript/TypeScript, Java, SQL, HTML/CSS, PowerShell, Bash, JSON, YAML, Godot 4.x, Unity, Windows desktop builds, and Android.
- When Programmer Mode is enabled and using the official OpenAI Responses API, reasoning effort is raised to `xhigh`; GPT-6.2 Sol also uses the supported `pro` reasoning mode. GPT-6.3 Astra uses `xhigh` because its Pro mode is not supported.
- Programmer Mode is optional and its extra reasoning can increase latency and API usage.
- The API key status stays unverified until the user runs the connection test in Settings.

## Model and API
- Default model: `gpt-6.2-sol`.
- Optional flag in Settings: `gpt-6.3-astra`.
- Official OpenAI endpoint: `https://api.openai.com/v1`.
- Official OpenAI requests use the Responses API.
- Third-party OpenAI-compatible endpoints use Chat Completions; if the provider rejects the optional `reasoning_effort` field, LegsAI retries without that field.
- Model availability and cost depend on the API project. Check current provider pricing and set a spend limit before use.

## API key setup
1. Open Settings in LegsAI.
2. Keep the OpenAI endpoint as `https://api.openai.com/v1`.
3. Keep the chosen model ID or use the optional model preset.
4. Enter the API key directly in the masked API key field and save.
5. Select “Check connection” to verify that the key, model, and API endpoint work.

The key is stored using the Windows credential store via keyring and is not embedded in source code or `settings.json`. Never paste a key into a chat, screenshot, issue, or public repository. API use and billing are separate from a ChatGPT subscription; an adult should supervise account and billing setup.

## Local Ollama
1. Install and start Ollama separately.
2. Download a model in Ollama, for example `qwen2.5:3b`.
3. In LegsAI Settings, choose “Use local Ollama”.
4. Confirm the model name matches the locally installed model, then check the connection.

Default local endpoint: `http://localhost:11434/v1`.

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

## Data and privacy
Chat history and non-secret settings are stored on the current Windows user account. API keys are stored via the operating system credential store when available. Messages are sent to the endpoint configured by the user. Local Ollama requests stay on the local machine when the endpoint points to localhost.
