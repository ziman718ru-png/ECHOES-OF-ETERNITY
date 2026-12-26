from __future__ import annotations

import html
import json
import os
import sys
import tempfile
import traceback
import urllib.error
import urllib.request
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

from PySide6.QtCore import Qt, QThread, Signal, QSize
from PySide6.QtGui import QColor, QFont, QPainter, QPen, QLinearGradient
from PySide6.QtWidgets import (
    QApplication,
    QCheckBox,
    QComboBox,
    QDialog,
    QDialogButtonBox,
    QFrame,
    QHBoxLayout,
    QLabel,
    QLineEdit,
    QListWidget,
    QListWidgetItem,
    QMainWindow,
    QMessageBox,
    QPushButton,
    QScrollArea,
    QSizePolicy,
    QTextBrowser,
    QTextEdit,
    QVBoxLayout,
    QWidget,
)


APP_NAME = "LegsAI"
APP_VERSION = "0.3.0"
DEFAULT_ENDPOINT = "https://api.openai.com/v1"
DEFAULT_MODEL = "gpt-6.2-sol"
DEFAULT_REASONING_EFFORT = "high"
VALID_REASONING_EFFORTS = {"medium", "high", "xhigh"}
SYSTEM_PROMPT = """You are LegsAI, a capable general-purpose AI assistant.

QUALITY STANDARD
- Understand the user's actual goal, constraints, and context before answering.
- For difficult questions, solve the problem carefully in stages, check calculations and assumptions, and verify that the final answer satisfies every stated requirement.
- Prefer correct, useful, specific answers over quick guesses. Never invent facts, sources, tests, actions, or results.
- If information is uncertain or may have changed, clearly say so and identify what would need current verification.
- When the request is ambiguous, make a reasonable assumption when safe; ask one focused clarification only when the missing detail blocks a useful answer.
- For coding tasks, use the dedicated coding profile when it is enabled. Otherwise provide complete working solutions, handle likely errors, preserve the user's existing project and conventions, and explain how to test the result.
- For long tasks, maintain continuity with earlier messages in this conversation and do not silently discard requirements.
- Correct earlier mistakes openly when you notice them.

COMMUNICATION
- Reply in the language used by the user unless asked otherwise.
- Make the response as detailed as the task needs, but avoid filler and repeated points.
- Use clear structure, examples, and concise explanations.
- Give a short explanation of important conclusions when it helps. Do not claim to reveal private internal reasoning; summarize the relevant checks and rationale instead.
- Keep advice safe, age-appropriate, and respectful.
"""

CODING_SYSTEM_PROMPT = """You are now operating as LegsAI's senior software-engineering and game-development assistant.

ENGINEERING WORKFLOW
- First understand the requested outcome, the existing project structure, engine/runtime version, target platform, and constraints.
- Inspect the supplied code and error messages before proposing changes. Trace bugs to their root cause rather than masking symptoms.
- Make the smallest reliable change that solves the problem. Preserve existing behavior, project structure, naming, APIs, assets, and user decisions unless a change is necessary.
- Never claim that code was run, a build succeeded, a file was changed, or a test passed unless that action actually happened and its result is known.
- For multi-file changes, list the exact files and explain the role of each change. Keep related files and configuration synchronized.
- Provide complete, executable code when asked to implement something. Do not leave TODOs, pseudocode, ellipses, or missing sections in a purported finished solution.
- Add input validation, error handling, safe defaults, useful diagnostics, and tests for edge cases.
- Consider performance, memory, threading, asynchronous work, compatibility, security, and failure recovery where relevant.
- When debugging, reproduce the likely failure from the evidence, state the cause, implement the correction, and add a regression test.
- Prefer official APIs and version-matched documentation. Never invent functions, classes, engine settings, package versions, or command-line flags.
- If an essential project file or API detail is missing, say exactly what is missing and avoid fabricating unseen code.

LANGUAGES AND PLATFORMS
- Be prepared to work with Python, C#, C++, GDScript, JavaScript/TypeScript, Java, SQL, HTML/CSS, PowerShell, Bash, JSON, YAML, and Git.
- For Godot, respect the specified Godot 4.x version, scene/resource paths, node ownership, signals, physics frames, and typed GDScript rules.
- For Unity, respect the specified Unity version, C# lifecycle, scenes, prefabs, input system, rendering pipeline, and platform-specific build settings.
- For desktop applications, account for Windows paths, packaging, installers, permissions, and missing runtime dependencies.
- For Android, account for minimum SDK, device memory, renderer compatibility, permissions, app lifecycle, and signed release builds.

CODE REVIEW AND EXPLANATION
- Look for security flaws, race conditions, resource leaks, null references, stale state, incorrect assumptions, and backward-compatibility problems.
- Explain the important design trade-offs in plain language and give exact build/test commands.
- Keep the user's language and skill level in mind. Teach enough to make the implementation maintainable without flooding the answer with unrelated theory.
- Do not expose private internal reasoning. Provide concise, verifiable engineering conclusions and test evidence instead.
"""


def app_data_dir() -> Path:
    override = os.environ.get("LEGAI_DATA_DIR")
    if override:
        folder = Path(override)
    elif os.name == "nt":
        folder = Path(os.environ.get("APPDATA", str(Path.home()))) / APP_NAME
    else:
        folder = Path.home() / ".legsai"
    folder.mkdir(parents=True, exist_ok=True)
    return folder


def config_path() -> Path:
    return app_data_dir() / "settings.json"


def chats_path() -> Path:
    return app_data_dir() / "chats.json"


def load_config() -> dict[str, Any]:
    defaults: dict[str, Any] = {
        "endpoint": DEFAULT_ENDPOINT,
        "model": DEFAULT_MODEL,
        "reasoning_effort": DEFAULT_REASONING_EFFORT,
        "coding_mode": False,
    }
    try:
        if config_path().exists():
            stored = json.loads(config_path().read_text(encoding="utf-8"))
            if isinstance(stored, dict):
                defaults["endpoint"] = str(stored.get("endpoint") or DEFAULT_ENDPOINT)
                stored_model = str(stored.get("model") or DEFAULT_MODEL)
                if (
                    defaults["endpoint"].rstrip("/") == DEFAULT_ENDPOINT
                    and stored_model in {"gpt-4o-mini", "gpt-4o", "gpt-4.1-mini"}
                ):
                    stored_model = DEFAULT_MODEL
                defaults["model"] = stored_model
                effort = str(stored.get("reasoning_effort") or DEFAULT_REASONING_EFFORT)
                defaults["reasoning_effort"] = (
                    effort if effort in VALID_REASONING_EFFORTS else DEFAULT_REASONING_EFFORT
                )
                defaults["coding_mode"] = bool(stored.get("coding_mode", False))
    except (OSError, ValueError, TypeError):
        pass
    return defaults


def save_config(config: dict[str, Any]) -> None:
    effort = str(config.get("reasoning_effort", DEFAULT_REASONING_EFFORT))
    safe = {
        "endpoint": str(config.get("endpoint", DEFAULT_ENDPOINT)).strip(),
        "model": str(config.get("model", DEFAULT_MODEL)).strip(),
        "reasoning_effort": effort if effort in VALID_REASONING_EFFORTS else DEFAULT_REASONING_EFFORT,
        "coding_mode": bool(config.get("coding_mode", False)),
    }
    config_path().write_text(
        json.dumps(safe, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )


def get_api_key() -> str:
    try:
        import keyring
        return keyring.get_password(APP_NAME, "api_key") or ""
    except Exception:
        return ""


def set_api_key(value: str) -> None:
    import keyring
    if value:
        keyring.set_password(APP_NAME, "api_key", value)
    else:
        try:
            keyring.delete_password(APP_NAME, "api_key")
        except Exception:
            pass


def is_local_endpoint(endpoint: str) -> bool:
    value = endpoint.lower()
    return "localhost" in value or "127.0.0.1" in value


def is_official_openai_endpoint(endpoint: str) -> bool:
    try:
        return urlparse(endpoint).hostname == "api.openai.com"
    except ValueError:
        return False


def extract_api_answer(result: dict[str, Any], responses_api: bool) -> str:
    if responses_api:
        direct_text = result.get("output_text")
        if isinstance(direct_text, str) and direct_text.strip():
            return direct_text.strip()
        pieces: list[str] = []
        for item in result.get("output", []):
            if not isinstance(item, dict) or item.get("type") != "message":
                continue
            for part in item.get("content", []):
                if isinstance(part, dict) and part.get("type") in {"output_text", "text"}:
                    text = part.get("text")
                    if isinstance(text, str) and text:
                        pieces.append(text)
        return "\n".join(pieces).strip()

    choices = result.get("choices")
    if not isinstance(choices, list) or not choices:
        return ""
    message = choices[0].get("message", {}) if isinstance(choices[0], dict) else {}
    content = message.get("content", "") if isinstance(message, dict) else ""
    if isinstance(content, list):
        pieces = []
        for part in content:
            if isinstance(part, dict) and part.get("type") in {"text", "output_text"}:
                pieces.append(str(part.get("text", "")))
        content = "\n".join(pieces)
    return str(content).strip()


def request_chat(
    endpoint: str,
    model: str,
    api_key: str,
    messages: list[dict[str, str]],
    reasoning_effort: str = DEFAULT_REASONING_EFFORT,
    coding_mode: bool = False,
    timeout: int = 180,
) -> str:
    endpoint = endpoint.strip().rstrip("/")
    model = model.strip()
    if not endpoint:
        raise ValueError("Укажи адрес API в настройках.")
    if not model:
        raise ValueError("Укажи название модели в настройках.")
    if not api_key and not is_local_endpoint(endpoint):
        raise ValueError(
            "Не настроен API-ключ. Открой «Настройки» и добавь ключ своего API-провайдера. "
            "Для локального Ollama ключ обычно не требуется."
        )

    effort = reasoning_effort if reasoning_effort in VALID_REASONING_EFFORTS else DEFAULT_REASONING_EFFORT
    if coding_mode:
        effort = "xhigh"
    instructions = SYSTEM_PROMPT
    if coding_mode:
        instructions += "\n\n" + CODING_SYSTEM_PROMPT

    responses_api = is_official_openai_endpoint(endpoint)
    if responses_api:
        url = endpoint + "/responses"
        reasoning: dict[str, str] = {"effort": effort}
        # GPT-6.2 Sol supports Pro reasoning mode; GPT-6.3 Astra uses xhigh instead.
        if coding_mode and model == "gpt-6.2-sol":
            reasoning["mode"] = "pro"
        payload: dict[str, Any] = {
            "model": model,
            "instructions": instructions,
            "input": messages,
            "reasoning": reasoning,
            "max_output_tokens": 8192,
        }
    else:
        url = endpoint + "/chat/completions"
        payload = {
            "model": model,
            "messages": [{"role": "system", "content": instructions}] + messages,
        }
        if not is_local_endpoint(endpoint):
            payload["reasoning_effort"] = effort

    headers = {"Content-Type": "application/json", "Accept": "application/json"}
    if api_key:
        headers["Authorization"] = "Bearer " + api_key

    def send_request(current_payload: dict[str, Any], allow_fallback: bool = True) -> dict[str, Any]:
        request = urllib.request.Request(
            url,
            data=json.dumps(current_payload, ensure_ascii=False).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                raw = response.read().decode("utf-8", errors="replace")
            parsed = json.loads(raw)
            if not isinstance(parsed, dict):
                raise RuntimeError("Сервер вернул ответ в неизвестном формате.")
            return parsed
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", errors="replace")
            try:
                error_data = json.loads(detail)
                message = (
                    error_data.get("error", {}).get("message")
                    or error_data.get("message")
                    or detail
                )
            except (ValueError, AttributeError):
                message = detail or str(error)
            message_text = str(message)
            lower_message = message_text.lower()
            if (
                allow_fallback
                and not responses_api
                and "reasoning_effort" in current_payload
                and (
                    "reasoning_effort" in lower_message
                    or "unsupported parameter" in lower_message
                    or "unknown parameter" in lower_message
                )
            ):
                compatible_payload = dict(current_payload)
                compatible_payload.pop("reasoning_effort", None)
                return send_request(compatible_payload, allow_fallback=False)
            raise RuntimeError(f"Ошибка API ({error.code}): {message_text[:900]}") from error
        except urllib.error.URLError as error:
            reason = getattr(error, "reason", error)
            raise RuntimeError(
                "Не удалось подключиться к серверу. Проверь интернет, адрес API "
                "или запущен ли локальный Ollama.\n" + str(reason)
            ) from error
        except TimeoutError as error:
            raise RuntimeError("Сервер слишком долго не отвечает. Попробуй ещё раз.") from error
        except json.JSONDecodeError as error:
            raise RuntimeError("Сервер вернул некорректный JSON.") from error

    result = send_request(payload)
    answer = extract_api_answer(result, responses_api)
    if not answer:
        raise RuntimeError("Модель вернула пустой ответ. Проверь выбранную модель и формат API.")
    return answer


class ApiWorker(QThread):
    succeeded = Signal(str)
    failed = Signal(str)

    def __init__(
        self,
        endpoint: str,
        model: str,
        api_key: str,
        messages: list[dict[str, str]],
        parent: QWidget | None = None,
        reasoning_effort: str = DEFAULT_REASONING_EFFORT,
    ):
        super().__init__(parent)
        self.endpoint = endpoint
        self.model = model
        self.api_key = api_key
        self.messages = messages
        self.reasoning_effort = (
            reasoning_effort if reasoning_effort in VALID_REASONING_EFFORTS
            else DEFAULT_REASONING_EFFORT
        )
        self.coding_mode = False

    def run(self) -> None:
        try:
            answer = request_chat(
                self.endpoint,
                self.model,
                self.api_key,
                self.messages,
                reasoning_effort=self.reasoning_effort,
                coding_mode=self.coding_mode,
            )
            self.succeeded.emit(answer)
        except Exception as error:
            self.failed.emit(str(error))


class LogoMark(QWidget):
    def __init__(self, size: int = 42, parent: QWidget | None = None):
        super().__init__(parent)
        self.setFixedSize(size, size)

    def paintEvent(self, event: Any) -> None:
        painter = QPainter(self)
        painter.setRenderHint(QPainter.RenderHint.Antialiasing)
        rect = self.rect().adjusted(1, 1, -1, -1)
        gradient = QLinearGradient(0, 0, self.width(), self.height())
        gradient.setColorAt(0, QColor("#5B8CFF"))
        gradient.setColorAt(1, QColor("#8B5CF6"))
        painter.setPen(Qt.PenStyle.NoPen)
        painter.setBrush(gradient)
        painter.drawRoundedRect(rect, 13, 13)
        pen = QPen(QColor("#FFFFFF"), max(2, self.width() * 0.075))
        pen.setCapStyle(Qt.PenCapStyle.RoundCap)
        pen.setJoinStyle(Qt.PenJoinStyle.RoundJoin)
        painter.setPen(pen)
        margin = self.width() * 0.28
        x1 = margin
        y1 = margin
        x2 = self.width() - margin
        y2 = self.height() - margin
        painter.drawLine(int(x1), int(y1), int(x1), int(y2))
        painter.drawLine(int(x1), int(y2), int(x2), int(y2))


class Composer(QTextEdit):
    send_requested = Signal()

    def __init__(self, parent: QWidget | None = None):
        super().__init__(parent)
        self.setPlaceholderText("Напиши сообщение для LegsAI…")
        self.setAcceptRichText(False)
        self.setFixedHeight(86)
        self.setTabChangesFocus(False)

    def keyPressEvent(self, event: Any) -> None:
        if event.key() in (Qt.Key.Key_Return, Qt.Key.Key_Enter):
            if event.modifiers() & Qt.KeyboardModifier.ShiftModifier:
                super().keyPressEvent(event)
            else:
                event.accept()
                self.send_requested.emit()
            return
        super().keyPressEvent(event)


class MessageBubble(QFrame):
    def __init__(self, role: str, content: str, parent: QWidget | None = None):
        super().__init__(parent)
        self.role = role
        self.setObjectName("messageBubble")
        self.setSizePolicy(QSizePolicy.Policy.Expanding, QSizePolicy.Policy.Minimum)

        outer = QVBoxLayout(self)
        outer.setContentsMargins(15, 11, 15, 12)
        outer.setSpacing(6)

        header = QHBoxLayout()
        name = QLabel("Вы" if role == "user" else "LegsAI")
        name.setObjectName("messageAuthor")
        header.addWidget(name)
        header.addStretch(1)
        stamp = QLabel(datetime.now().strftime("%H:%M"))
        stamp.setObjectName("messageTime")
        header.addWidget(stamp)
        outer.addLayout(header)

        body = QTextBrowser()
        body.setObjectName("messageBody")
        body.setOpenExternalLinks(False)
        body.setReadOnly(True)
        body.setFrameShape(QFrame.Shape.NoFrame)
        body.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        body.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        body.setTextInteractionFlags(Qt.TextInteractionFlag.TextSelectableByMouse)
        body.setStyleSheet(
            "QTextBrowser { background: transparent; color: #E5EAF5; "
            "border: none; padding: 0; font-size: 14px; }"
        )
        if role == "assistant":
            body.setMarkdown(content)
        else:
            body.setPlainText(content)
        body.document().setDocumentMargin(0)
        body.document().adjustSize()
        height = int(body.document().size().height()) + 15
        body.setFixedHeight(max(25, min(height, 520)))
        outer.addWidget(body)

        if role == "user":
            self.setStyleSheet(
                "#messageBubble { background: #24324D; border: 1px solid #344565; border-radius: 14px; }"
            )
        else:
            self.setStyleSheet(
                "#messageBubble { background: #151F33; border: 1px solid #26344D; border-radius: 14px; }"
            )


class SettingsDialog(QDialog):
    def __init__(self, config: dict[str, str], parent: QWidget | None = None):
        super().__init__(parent)
        self.setWindowTitle("Настройки LegsAI")
        self.setModal(True)
        self.setMinimumWidth(520)
        self.config = dict(config)
        self.worker: ApiWorker | None = None

        root = QVBoxLayout(self)
        root.setContentsMargins(24, 22, 24, 20)
        root.setSpacing(13)

        title = QLabel("Подключение ИИ")
        title.setObjectName("dialogTitle")
        root.addWidget(title)
        description = QLabel(
            "LegsAI — оболочка чата. Ответы генерирует выбранная модель через API "
            "или локальный сервер Ollama."
        )
        description.setWordWrap(True)
        description.setObjectName("mutedText")
        root.addWidget(description)

        root.addWidget(self._field_label("API endpoint"))
        self.endpoint = QLineEdit(self.config.get("endpoint", DEFAULT_ENDPOINT))
        self.endpoint.setPlaceholderText("https://api.example.com/v1")
        root.addWidget(self.endpoint)

        local_button = QPushButton("Использовать локальный Ollama")
        local_button.setObjectName("secondaryButton")
        local_button.clicked.connect(self.use_ollama)
        root.addWidget(local_button)

        root.addWidget(self._field_label("Название модели"))
        self.model = QLineEdit(self.config.get("model", DEFAULT_MODEL))
        self.model.setPlaceholderText("Например: gpt-6.2-sol или qwen2.5:3b")
        root.addWidget(self.model)

        preset_row = QHBoxLayout()
        self.max_model_button = QPushButton("Максимум: GPT-6.3 Astra")
        self.max_model_button.setObjectName("secondaryButton")
        self.max_model_button.clicked.connect(self.use_max_model)
        preset_row.addWidget(self.max_model_button)
        preset_row.addStretch(1)
        root.addLayout(preset_row)

        root.addWidget(self._field_label("Глубина мышления"))
        self.reasoning_combo = QComboBox()
        self.reasoning_combo.addItem("Средняя — быстрее", "medium")
        self.reasoning_combo.addItem("Высокая — умнее", "high")
        self.reasoning_combo.addItem("Очень высокая — сложные задачи", "xhigh")
        current_effort = self.config.get("reasoning_effort", DEFAULT_REASONING_EFFORT)
        selected_effort = self.reasoning_combo.findData(current_effort)
        self.reasoning_combo.setCurrentIndex(max(0, selected_effort))
        root.addWidget(self.reasoning_combo)

        root.addWidget(self._field_label("API key"))
        self.key = QLineEdit()
        self.key.setEchoMode(QLineEdit.EchoMode.Password)
        self.key.setPlaceholderText("Вставь ключ провайдера; оставь пустым, чтобы сохранить прежний")
        root.addWidget(self.key)

        self.remove_key = QCheckBox("Удалить сохранённый API key")
        root.addWidget(self.remove_key)

        note = QLabel(
            "Для OpenAI оставь адрес https://api.openai.com/v1. Ключ добавляется только "
            "в это поле и хранится в защищённом хранилище Windows — не отправляй его в чат. "
            "API и его расходы отдельны от ChatGPT. Настройку оплаты и лимитов должен "
            "контролировать родитель или опекун. Для Ollama нужен установленный локальный сервер."
        )
        note.setWordWrap(True)
        note.setObjectName("mutedText")
        root.addWidget(note)

        self.test_status = QLabel("")
        self.test_status.setWordWrap(True)
        self.test_status.setObjectName("mutedText")
        root.addWidget(self.test_status)

        actions = QHBoxLayout()
        self.test_button = QPushButton("Проверить подключение")
        self.test_button.setObjectName("secondaryButton")
        self.test_button.clicked.connect(self.test_connection)
        actions.addWidget(self.test_button)
        actions.addStretch(1)
        buttons = QDialogButtonBox(
            QDialogButtonBox.StandardButton.Save | QDialogButtonBox.StandardButton.Cancel
        )
        buttons.accepted.connect(self.accept)
        buttons.rejected.connect(self.reject)
        actions.addWidget(buttons)
        root.addLayout(actions)

    def _field_label(self, value: str) -> QLabel:
        label = QLabel(value)
        label.setObjectName("fieldLabel")
        return label

    def use_ollama(self) -> None:
        self.endpoint.setText("http://localhost:11434/v1")
        self.model.setText("qwen2.5:3b")
        self.reasoning_combo.setCurrentIndex(self.reasoning_combo.findData("medium"))
        self.test_status.setText(
            "Выбран локальный адрес. Убедись, что Ollama запущен и модель qwen2.5:3b загружена."
        )

    def use_max_model(self) -> None:
        self.model.setText("gpt-6.3-astra")
        self.reasoning_combo.setCurrentIndex(self.reasoning_combo.findData("high"))
        self.test_status.setText(
            "Выбрана флагманская модель GPT-6.3 Astra. Она может стоить заметно дороже "
            "GPT-6.2 Sol — проверь тариф API перед отправкой сообщений."
        )

    def test_connection(self) -> None:
        if self.worker and self.worker.isRunning():
            return
        endpoint = self.endpoint.text().strip()
        model = self.model.text().strip()
        key = self.key.text().strip() or get_api_key()
        self.test_button.setEnabled(False)
        self.test_status.setText("Проверяю подключение…")
        self.worker = ApiWorker(
            endpoint,
            model,
            key,
            [{"role": "user", "content": "Reply with exactly: LegsAI connection successful."}],
            self,
            str(self.reasoning_combo.currentData()),
        )
        self.worker.succeeded.connect(self._test_succeeded)
        self.worker.failed.connect(self._test_failed)
        self.worker.finished.connect(lambda: self.test_button.setEnabled(True))
        self.worker.start()

    def _test_succeeded(self, answer: str) -> None:
        self.test_status.setText("Подключение работает. Модель ответила: " + answer[:180])

    def _test_failed(self, error: str) -> None:
        self.test_status.setText("Не удалось подключиться: " + error[:600])

    def reject(self) -> None:
        if self.worker and self.worker.isRunning():
            self.test_status.setText("Проверка ещё выполняется. Закрой окно после её завершения.")
            return
        super().reject()

    def closeEvent(self, event: Any) -> None:
        if self.worker and self.worker.isRunning():
            self.test_status.setText("Проверка ещё выполняется. Закрой окно после её завершения.")
            event.ignore()
            return
        event.accept()

    def accept(self) -> None:
        endpoint = self.endpoint.text().strip()
        model = self.model.text().strip()
        if not endpoint or not model:
            QMessageBox.warning(self, "Не хватает настроек", "Заполни API endpoint и название модели.")
            return
        self.config = {
            "endpoint": endpoint,
            "model": model,
            "reasoning_effort": str(self.reasoning_combo.currentData()),
        }
        try:
            save_config(self.config)
            if self.remove_key.isChecked():
                set_api_key("")
            elif self.key.text().strip():
                set_api_key(self.key.text().strip())
        except Exception as error:
            QMessageBox.critical(
                self,
                "Не удалось сохранить настройки",
                "Проверь доступ к хранилищу учётных данных Windows.\n\n" + str(error),
            )
            return
        super().accept()


class MainWindow(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle("LegsAI")
        self.setMinimumSize(900, 600)
        self.resize(1180, 760)
        self.config = load_config()
        self.chats = self._load_chats()
        self.active_id: str | None = None
        self.worker: ApiWorker | None = None
        self.busy = False

        if self.chats:
            self.active_id = self.chats[0]["id"]
        else:
            self._new_chat()

        self._build_ui()
        self._refresh_chat_list()
        self._render_messages()
        self._update_connection_status()

    def _load_chats(self) -> list[dict[str, Any]]:
        try:
            data = json.loads(chats_path().read_text(encoding="utf-8"))
            conversations = data.get("conversations", [])
            valid = []
            for chat in conversations:
                if isinstance(chat, dict) and chat.get("id") and isinstance(chat.get("messages"), list):
                    valid.append(chat)
            return valid
        except (OSError, ValueError, TypeError):
            return []

    def _save_chats(self) -> None:
        chats_path().write_text(
            json.dumps({"conversations": self.chats}, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )

    def _new_chat(self) -> None:
        chat = {
            "id": uuid.uuid4().hex,
            "title": "Новый чат",
            "messages": [],
            "updated": datetime.now().isoformat(timespec="seconds"),
        }
        self.chats.insert(0, chat)
        self.active_id = chat["id"]
        self._save_chats()

    def _active_chat(self) -> dict[str, Any] | None:
        for chat in self.chats:
            if chat["id"] == self.active_id:
                return chat
        return None

    def _build_ui(self) -> None:
        central = QWidget()
        central.setObjectName("root")
        self.setCentralWidget(central)
        root = QHBoxLayout(central)
        root.setContentsMargins(0, 0, 0, 0)
        root.setSpacing(0)

        sidebar = QFrame()
        sidebar.setObjectName("sidebar")
        sidebar.setFixedWidth(258)
        side = QVBoxLayout(sidebar)
        side.setContentsMargins(16, 20, 16, 16)
        side.setSpacing(12)

        brand = QHBoxLayout()
        brand.addWidget(LogoMark(42))
        brand_text = QVBoxLayout()
        brand_text.setSpacing(0)
        brand_name = QLabel("LegsAI")
        brand_name.setObjectName("brandName")
        brand_sub = QLabel("YOUR AI WORKSPACE")
        brand_sub.setObjectName("brandSub")
        brand_text.addWidget(brand_name)
        brand_text.addWidget(brand_sub)
        brand.addLayout(brand_text)
        brand.addStretch(1)
        side.addLayout(brand)

        self.new_chat_button = QPushButton("+  Новый чат")
        self.new_chat_button.setObjectName("newChatButton")
        self.new_chat_button.setCursor(Qt.CursorShape.PointingHandCursor)
        self.new_chat_button.clicked.connect(self.create_new_chat)
        side.addWidget(self.new_chat_button)

        recent = QLabel("ПОСЛЕДНИЕ ДИАЛОГИ")
        recent.setObjectName("sectionLabel")
        side.addWidget(recent)

        self.chat_list = QListWidget()
        self.chat_list.setObjectName("chatList")
        self.chat_list.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self.chat_list.currentItemChanged.connect(self._on_chat_selected)
        self.chat_list.customContextMenuRequested.connect(self._chat_context_menu)
        side.addWidget(self.chat_list, 1)

        self.settings_button = QPushButton("⚙  Настройки")
        self.settings_button.setObjectName("settingsButton")
        self.settings_button.clicked.connect(self.open_settings)
        side.addWidget(self.settings_button)

        version = QLabel("LegsAI Desktop  •  v" + APP_VERSION)
        version.setObjectName("versionLabel")
        side.addWidget(version)

        root.addWidget(sidebar)

        main = QWidget()
        main.setObjectName("mainArea")
        main_layout = QVBoxLayout(main)
        main_layout.setContentsMargins(28, 20, 28, 18)
        main_layout.setSpacing(14)

        header = QHBoxLayout()
        title_col = QVBoxLayout()
        title_col.setSpacing(2)
        self.chat_title = QLabel("Новый чат")
        self.chat_title.setObjectName("chatTitle")
        self.chat_subtitle = QLabel("Общайся, задавай вопросы и работай с идеями")
        self.chat_subtitle.setObjectName("mutedText")
        title_col.addWidget(self.chat_title)
        title_col.addWidget(self.chat_subtitle)
        header.addLayout(title_col)
        header.addStretch(1)
        self.coding_mode_toggle = QCheckBox("Режим программиста")
        self.coding_mode_toggle.setChecked(bool(self.config.get("coding_mode", False)))
        self.coding_mode_toggle.setToolTip(
            "Усиливает инструкции для разработки, включает очень высокий уровень рассуждения "
            "и Pro-режим для GPT-6.2 Sol. Запросы могут быть медленнее и расходовать больше токенов."
        )
        self.coding_mode_toggle.toggled.connect(self._set_coding_mode)
        header.addWidget(self.coding_mode_toggle)

        self.connection_status = QLabel("●  Настройка подключения")
        self.connection_status.setObjectName("connectionStatus")
        header.addWidget(self.connection_status)
        main_layout.addLayout(header)

        divider = QFrame()
        divider.setFrameShape(QFrame.Shape.HLine)
        divider.setObjectName("divider")
        main_layout.addWidget(divider)

        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        self.scroll.setFrameShape(QFrame.Shape.NoFrame)
        self.scroll.setObjectName("chatScroll")
        self.message_host = QWidget()
        self.message_layout = QVBoxLayout(self.message_host)
        self.message_layout.setContentsMargins(4, 8, 4, 12)
        self.message_layout.setSpacing(12)
        self.message_layout.addStretch(1)
        self.scroll.setWidget(self.message_host)
        main_layout.addWidget(self.scroll, 1)

        composer_frame = QFrame()
        composer_frame.setObjectName("composerFrame")
        composer_layout = QVBoxLayout(composer_frame)
        composer_layout.setContentsMargins(12, 10, 12, 10)
        composer_layout.setSpacing(8)
        row = QHBoxLayout()
        row.setSpacing(10)
        self.composer = Composer()
        self.composer.send_requested.connect(self.send_message)
        row.addWidget(self.composer, 1)
        self.send_button = QPushButton("Отправить  ➤")
        self.send_button.setObjectName("sendButton")
        self.send_button.setMinimumWidth(132)
        self.send_button.setMinimumHeight(46)
        self.send_button.clicked.connect(self.send_message)
        row.addWidget(self.send_button, 0, Qt.AlignmentFlag.AlignBottom)
        composer_layout.addLayout(row)
        foot = QHBoxLayout()
        hint = QLabel("Enter — отправить     Shift + Enter — новая строка")
        hint.setObjectName("versionLabel")
        foot.addWidget(hint)
        foot.addStretch(1)
        self.activity_label = QLabel("Сообщения сохраняются на этом устройстве")
        self.activity_label.setObjectName("versionLabel")
        foot.addWidget(self.activity_label)
        composer_layout.addLayout(foot)
        main_layout.addWidget(composer_frame)

        root.addWidget(main, 1)

    def _refresh_chat_list(self) -> None:
        self.chat_list.blockSignals(True)
        self.chat_list.clear()
        selected_row = 0
        for index, chat in enumerate(self.chats):
            title = str(chat.get("title") or "Новый чат")
            if len(title) > 30:
                title = title[:29] + "…"
            item = QListWidgetItem("  " + title)
            item.setData(Qt.ItemDataRole.UserRole, chat["id"])
            item.setSizeHint(QSize(205, 43))
            self.chat_list.addItem(item)
            if chat["id"] == self.active_id:
                selected_row = index
        if self.chats:
            self.chat_list.setCurrentRow(selected_row)
        self.chat_list.blockSignals(False)

    def _on_chat_selected(self, current: QListWidgetItem | None, previous: QListWidgetItem | None) -> None:
        if not current:
            return
        chat_id = current.data(Qt.ItemDataRole.UserRole)
        if chat_id and chat_id != self.active_id:
            self.active_id = chat_id
            self._render_messages()

    def _chat_context_menu(self, position: Any) -> None:
        item = self.chat_list.itemAt(position)
        if item is None:
            return
        chat_id = item.data(Qt.ItemDataRole.UserRole)
        chat = next((entry for entry in self.chats if entry["id"] == chat_id), None)
        if chat is None:
            return
        answer = QMessageBox.question(
            self,
            "Удалить диалог",
            f"Удалить диалог «{chat.get('title', 'Новый чат')}»?",
            QMessageBox.StandardButton.Yes | QMessageBox.StandardButton.No,
            QMessageBox.StandardButton.No,
        )
        if answer == QMessageBox.StandardButton.Yes:
            self.chats = [entry for entry in self.chats if entry["id"] != chat_id]
            if not self.chats:
                self._new_chat()
            elif self.active_id == chat_id:
                self.active_id = self.chats[0]["id"]
            self._save_chats()
            self._refresh_chat_list()
            self._render_messages()

    def create_new_chat(self) -> None:
        if self.busy:
            return
        self._new_chat()
        self._refresh_chat_list()
        self._render_messages()

    def _clear_message_widgets(self) -> None:
        while self.message_layout.count():
            item = self.message_layout.takeAt(0)
            widget = item.widget()
            if widget:
                widget.deleteLater()
        self.message_layout.addStretch(1)

    def _render_messages(self) -> None:
        self._clear_message_widgets()
        chat = self._active_chat()
        title = chat.get("title", "Новый чат") if chat else "Новый чат"
        self.chat_title.setText(title)
        self.chat_subtitle.setText(
            "Общайся, задавай вопросы и работай с идеями" if not chat or not chat["messages"]
            else f"{len(chat['messages'])} сообщений в этом диалоге"
        )
        if not chat or not chat["messages"]:
            welcome = QFrame()
            welcome.setObjectName("welcomeCard")
            welcome_layout = QVBoxLayout(welcome)
            welcome_layout.setContentsMargins(30, 30, 30, 30)
            welcome_layout.setSpacing(10)
            icon = LogoMark(58)
            icon.setFixedSize(58, 58)
            welcome_layout.addWidget(icon, 0, Qt.AlignmentFlag.AlignHCenter)
            heading = QLabel("Привет! Я LegsAI")
            heading.setObjectName("welcomeTitle")
            heading.setAlignment(Qt.AlignmentFlag.AlignCenter)
            welcome_layout.addWidget(heading)
            explainer = QLabel(
                "Я помогу разобраться в вопросах, придумать идеи, написать текст "
                "и объяснить сложные темы. Напиши первое сообщение ниже."
            )
            explainer.setObjectName("welcomeText")
            explainer.setWordWrap(True)
            explainer.setAlignment(Qt.AlignmentFlag.AlignCenter)
            welcome_layout.addWidget(explainer)
            self.message_layout.insertWidget(0, welcome, 0, Qt.AlignmentFlag.AlignHCenter)
        else:
            for message in chat["messages"]:
                role = message.get("role", "assistant")
                if role not in ("user", "assistant"):
                    continue
                bubble = MessageBubble(role, str(message.get("content", "")))
                self.message_layout.insertWidget(self.message_layout.count() - 1, bubble)
        self._scroll_to_bottom()

    def _scroll_to_bottom(self) -> None:
        scrollbar = self.scroll.verticalScrollBar()
        scrollbar.setValue(scrollbar.maximum())

    def _set_coding_mode(self, enabled: bool) -> None:
        self.config["coding_mode"] = bool(enabled)
        try:
            save_config(self.config)
        except Exception as error:
            QMessageBox.warning(
                self,
                "Не удалось сохранить режим",
                "Настройка действует до закрытия приложения, но не сохранилась.\n\n" + str(error),
            )
        if enabled:
            self.activity_label.setText("Режим программиста: усиленный анализ кода включён")
        else:
            self.activity_label.setText("Обычный режим общения включён")

    def _update_connection_status(self) -> None:
        endpoint = self.config.get("endpoint", DEFAULT_ENDPOINT)
        if is_local_endpoint(endpoint):
            label = "●  Локальный сервер"
            color = "#7DD3A7"
        elif get_api_key():
            label = "●  Ключ сохранён · проверь соединение"
            color = "#F5C46A"
        else:
            label = "●  Требуется настройка"
            color = "#F5C46A"
        self.connection_status.setText(label)
        self.connection_status.setStyleSheet(f"color: {color}; font-size: 12px;")

    def open_settings(self) -> None:
        dialog = SettingsDialog(self.config, self)
        if dialog.exec() == QDialog.DialogCode.Accepted:
            self.config = dialog.config
            self._update_connection_status()

    def send_message(self) -> None:
        if self.busy:
            return
        text = self.composer.toPlainText().strip()
        if not text:
            return
        chat = self._active_chat()
        if chat is None:
            self._new_chat()
            chat = self._active_chat()
        if chat is None:
            return

        chat["messages"].append({"role": "user", "content": text})
        if chat.get("title") == "Новый чат":
            chat["title"] = text.replace("\n", " ")[:32] or "Новый чат"
        chat["updated"] = datetime.now().isoformat(timespec="seconds")
        self.composer.clear()
        self._save_chats()
        self._refresh_chat_list()
        self._render_messages()

        self.busy = True
        self.send_button.setEnabled(False)
        self.new_chat_button.setEnabled(False)
        self.activity_label.setText("LegsAI готовит ответ…")
        self._show_thinking()
        messages = [
            {"role": item["role"], "content": str(item["content"])}
            for item in chat["messages"]
            if item.get("role") in ("user", "assistant")
        ]
        self.worker = ApiWorker(
            self.config.get("endpoint", DEFAULT_ENDPOINT),
            self.config.get("model", DEFAULT_MODEL),
            get_api_key(),
            messages,
            self,
            self.config.get("reasoning_effort", DEFAULT_REASONING_EFFORT),
        )
        self.worker.coding_mode = bool(self.config.get("coding_mode", False))
        self.worker.succeeded.connect(self._on_answer)
        self.worker.failed.connect(self._on_error)
        self.worker.finished.connect(self._on_worker_finished)
        self.worker.start()

    def _show_thinking(self) -> None:
        self.thinking = QLabel("  LegsAI думает…")
        self.thinking.setObjectName("thinkingLabel")
        self.message_layout.insertWidget(self.message_layout.count() - 1, self.thinking)
        self._scroll_to_bottom()

    def _remove_thinking(self) -> None:
        thinking = getattr(self, "thinking", None)
        if thinking:
            self.message_layout.removeWidget(thinking)
            thinking.deleteLater()
            self.thinking = None

    def _on_answer(self, answer: str) -> None:
        self._remove_thinking()
        chat = self._active_chat()
        if chat is None:
            return
        chat["messages"].append({"role": "assistant", "content": answer})
        chat["updated"] = datetime.now().isoformat(timespec="seconds")
        self._save_chats()
        self._render_messages()
        self.activity_label.setText("Ответ получен")

    def _on_error(self, error: str) -> None:
        self._remove_thinking()
        self.activity_label.setText("Не удалось получить ответ")
        QMessageBox.warning(self, "LegsAI не смог ответить", error)

    def _on_worker_finished(self) -> None:
        self.busy = False
        self.send_button.setEnabled(True)
        self.new_chat_button.setEnabled(True)
        self.composer.setFocus()
        self.worker = None

    def closeEvent(self, event: Any) -> None:
        if self.worker and self.worker.isRunning():
            QMessageBox.information(
                self,
                "Запрос выполняется",
                "Дождись ответа или ошибки LegsAI, после этого приложение можно закрыть.",
            )
            event.ignore()
            return
        event.accept()


STYLE = r"""
QMainWindow, QWidget#root { background: #0B1020; color: #E8EEF9; font-family: "Segoe UI"; }
QFrame#sidebar { background: #0E1628; border-right: 1px solid #202B40; }
QLabel#brandName { color: #F7F9FF; font-size: 21px; font-weight: 750; }
QLabel#brandSub { color: #72819B; font-size: 9px; font-weight: 700; letter-spacing: 1.3px; }
QLabel#sectionLabel { color: #75839D; font-size: 10px; font-weight: 700; letter-spacing: 1px; padding: 8px 4px 2px 4px; }
QPushButton { color: #EAF0FA; background: #1B2940; border: 1px solid #2B3B56; border-radius: 9px; padding: 10px 13px; font-size: 13px; }
QPushButton:hover { background: #263752; border-color: #47618B; }
QPushButton:disabled { color: #708099; background: #182237; border-color: #243149; }
QPushButton#newChatButton { background: #536FF2; border: none; border-radius: 9px; padding: 12px; font-weight: 650; }
QPushButton#newChatButton:hover, QPushButton#sendButton:hover { background: #6681FF; }
QPushButton#settingsButton { text-align: left; background: transparent; border: 1px solid #29364C; }
QPushButton#sendButton { background: #536FF2; border: none; border-radius: 9px; padding: 12px 16px; font-weight: 650; }
QListWidget#chatList { background: transparent; border: none; outline: none; color: #B7C3D7; }
QListWidget#chatList::item { border-radius: 8px; padding: 9px 5px; margin: 2px 0; }
QListWidget#chatList::item:hover { background: #18253B; }
QListWidget#chatList::item:selected { background: #202F4B; color: #FFFFFF; }
QWidget#mainArea { background: #0B1020; }
QLabel#chatTitle { color: #F4F7FF; font-size: 19px; font-weight: 700; }
QLabel#mutedText { color: #8A98AF; font-size: 12px; }
QLabel#versionLabel { color: #687790; font-size: 10px; }
QLabel#connectionStatus { font-size: 12px; }
QFrame#divider { color: #202B40; background: #202B40; max-height: 1px; }
QScrollArea#chatScroll { background: transparent; border: none; }
QFrame#composerFrame { background: #121D31; border: 1px solid #293852; border-radius: 13px; }
QTextEdit { background: transparent; border: none; color: #F1F5FC; font-size: 14px; selection-background-color: #405B9A; }
QTextEdit QScrollBar:vertical { width: 5px; background: transparent; }
QLabel#thinkingLabel { color: #9AADE0; font-size: 13px; padding: 10px; }
QLabel#messageAuthor { color: #DCE7FA; font-size: 12px; font-weight: 700; }
QLabel#messageTime { color: #71819C; font-size: 10px; }
QFrame#welcomeCard { background: #111C30; border: 1px solid #263651; border-radius: 18px; max-width: 520px; }
QLabel#welcomeTitle { color: #F7F9FF; font-size: 24px; font-weight: 750; }
QLabel#welcomeText { color: #9BAAC1; font-size: 13px; }
QDialog { background: #10192B; color: #EAF0FA; }
QLabel#dialogTitle { color: #F5F7FF; font-size: 22px; font-weight: 750; }
QLabel#fieldLabel { color: #D7E1F2; font-size: 12px; font-weight: 650; margin-top: 5px; }
QLineEdit { background: #0B1425; color: #F4F7FC; border: 1px solid #31425F; border-radius: 8px; padding: 11px; selection-background-color: #405B9A; }
QLineEdit:focus { border-color: #6C83F8; }
QCheckBox { color: #9EADC3; spacing: 8px; }
QCheckBox::indicator { width: 15px; height: 15px; }
QPushButton#secondaryButton { background: #1B2940; }
QDialogButtonBox QPushButton { min-width: 76px; }
QMessageBox { background: #111C30; }
QMessageBox QLabel { color: #EAF0FA; min-width: 300px; }
"""


def smoke_test() -> int:
    os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
    os.environ.setdefault("LEGAI_DATA_DIR", str(Path(tempfile.gettempdir()) / "legsai-smoke"))
    app = QApplication([])
    window = MainWindow()
    assert window.windowTitle() == "LegsAI"
    assert window.chat_list.count() >= 1
    assert window.composer is not None
    assert window.send_button is not None
    assert window.config.get("model") == DEFAULT_MODEL
    assert window.config.get("reasoning_effort") in VALID_REASONING_EFFORTS
    assert "root cause" in CODING_SYSTEM_PROMPT
    assert "GDScript" in CODING_SYSTEM_PROMPT
    assert window.coding_mode_toggle.isChecked() == bool(window.config.get("coding_mode", False))
    assert extract_api_answer(
        {"output": [{"type": "message", "content": [{"type": "output_text", "text": "OK"}]}]},
        True,
    ) == "OK"
    assert extract_api_answer(
        {"choices": [{"message": {"content": "OK"}}]},
        False,
    ) == "OK"
    window.close()
    print("LEGSAI_REASONING_TEST_OK")
    print("LEGSAI_GUI_SMOKE_TEST_OK")
    return 0


def main() -> int:
    if "--smoke-test" in sys.argv:
        return smoke_test()
    app = QApplication(sys.argv)
    app.setApplicationName(APP_NAME)
    app.setOrganizationName(APP_NAME)
    app.setFont(QFont("Segoe UI", 10))
    app.setStyleSheet(STYLE)
    window = MainWindow()
    window.show()
    return app.exec()


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception:
        traceback.print_exc()
        raise
