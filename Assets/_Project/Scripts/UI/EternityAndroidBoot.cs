using System.Collections;
using UnityEngine;
using UnityEngine.UI;
using UnityEngine.EventSystems;

/// <summary>
/// Self-contained mobile boot screen for ECHOES OF ETERNITY.
/// Creates its own Canvas, background, loading panel and main menu.
/// Attach to a scene object OR let the runtime initializer create it.
/// Uses Unity UI and the built-in legacy font; no external art assets required.
/// </summary>
public sealed class EternityAndroidBoot : MonoBehaviour
{
    private const float LoadDuration = 4.8f;
    private Canvas canvas;
    private RectTransform root;
    private Image background;
    private Image progressFill;
    private Text progressText;
    private Text statusText;
    private GameObject loadingGroup;
    private GameObject menuGroup;
    private Button playButton;
    private float elapsed;
    private bool finished;

    private readonly string[] stages =
    {
        "ПРОВЕРКА ИГРОВЫХ ФАЙЛОВ",
        "ПОДГОТОВКА МИРА ЭТЕРИИ",
        "СИНХРОНИЗАЦИЯ РЕСУРСОВ",
        "ЗАВЕРШЕНИЕ ПОДГОТОВКИ"
    };

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
    private static void AutoCreate()
    {
        if (FindObjectOfType<EternityAndroidBoot>() != null) return;
        var go = new GameObject("Eternity Android Boot");
        DontDestroyOnLoad(go);
        go.AddComponent<EternityAndroidBoot>();
    }

    private void Awake()
    {
        DontDestroyOnLoad(gameObject);
        Application.targetFrameRate = 60;
        Screen.sleepTimeout = SleepTimeout.NeverSleep;
        Screen.orientation = ScreenOrientation.AutoRotation;
        BuildInterface();
        StartCoroutine(LoadingSequence());
    }

    private void Update()
    {
        if (background != null)
        {
            // Gentle drifting light: inexpensive and smooth on mobile devices.
            float pulse = 0.5f + 0.5f * Mathf.Sin(Time.unscaledTime * 0.32f);
            background.color = Color.Lerp(
                new Color(0.52f, 0.60f, 0.78f, 1f),
                new Color(0.78f, 0.68f, 0.92f, 1f), pulse * 0.18f);
        }

        if (playButton != null && menuGroup.activeSelf)
        {
            float pulse = 1f + Mathf.Sin(Time.unscaledTime * 2.2f) * 0.018f;
            playButton.transform.localScale = Vector3.one * pulse;
        }
    }

    private void BuildInterface()
    {
        var canvasObject = new GameObject("Eternity Canvas", typeof(RectTransform), typeof(Canvas),
            typeof(CanvasScaler), typeof(GraphicRaycaster));
        canvas = canvasObject.GetComponent<Canvas>();
        canvas.renderMode = RenderMode.ScreenSpaceOverlay;
        canvas.sortingOrder = 100;
        var scaler = canvasObject.GetComponent<CanvasScaler>();
        scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
        scaler.referenceResolution = new Vector2(1080, 1920);
        scaler.matchWidthOrHeight = 0.5f;
        root = canvasObject.GetComponent<RectTransform>();

        if (FindObjectOfType<EventSystem>() == null)
        {
            var eventObject = new GameObject("EventSystem", typeof(EventSystem),
                typeof(StandaloneInputModule));
            DontDestroyOnLoad(eventObject);
        }

        background = MakeImage("Atmosphere", root,
            new Color(0.10f, 0.13f, 0.24f, 1f), Vector2.zero, Vector2.one);
        background.raycastTarget = false;

        // Layered translucent panels create depth without heavy shaders.
        MakePanel("Lower vignette", root, new Color(0.025f, 0.035f, 0.075f, 0.76f),
            new Vector2(0f, 0f), new Vector2(1f, 0.48f));
        MakePanel("Upper shade", root, new Color(0.035f, 0.045f, 0.095f, 0.35f),
            new Vector2(0f, 0.72f), new Vector2(1f, 1f));

        // Decorative celestial rings and tiny stars.
        AddRing(root, new Vector2(0.5f, 0.66f), 500f, 5f, new Color(0.70f, 0.77f, 1f, 0.16f));
        AddRing(root, new Vector2(0.5f, 0.66f), 390f, 2f, new Color(0.85f, 0.70f, 1f, 0.22f));
        for (int i = 0; i < 34; i++)
        {
            float x = Mathf.Repeat((i * 0.618f) + 0.13f, 1f);
            float y = Mathf.Repeat((i * 0.377f) + 0.21f, 1f);
            float s = (i % 5 == 0) ? 5f : 2.5f;
            var star = MakeImage("Star " + i, root, new Color(0.78f, 0.84f, 1f, 0.45f),
                new Vector2(x, y), new Vector2(x, y));
            star.rectTransform.sizeDelta = new Vector2(s, s);
            star.raycastTarget = false;
        }

        MakeText("Game title", root, "E C H O E S\nO F   E T E R N I T Y", 54,
            new Color(0.91f, 0.92f, 1f, 1f), new Vector2(0.08f, 0.69f),
            new Vector2(0.92f, 0.84f), TextAnchor.MiddleCenter, FontStyle.Bold);
        MakeText("Subtitle", root, "ПРОБУДИ ЭХО ВЕЧНОСТИ", 21,
            new Color(0.69f, 0.75f, 0.91f, 0.9f), new Vector2(0.1f, 0.64f),
            new Vector2(0.9f, 0.69f), TextAnchor.MiddleCenter, FontStyle.Normal);

        loadingGroup = new GameObject("Loading Group", typeof(RectTransform));
        loadingGroup.transform.SetParent(root, false);
        Stretch(loadingGroup.GetComponent<RectTransform>(), new Vector2(0.08f, 0.07f),
            new Vector2(0.92f, 0.31f));

        MakeText("Loading heading", loadingGroup.transform, "ПОДГОТОВКА ЭТЕРИИ", 25,
            new Color(0.91f, 0.92f, 1f, 1f), new Vector2(0f, 0.68f),
            new Vector2(1f, 0.95f), TextAnchor.MiddleCenter, FontStyle.Bold);
        statusText = MakeText("Status", loadingGroup.transform, stages[0], 17,
            new Color(0.67f, 0.74f, 0.9f, 1f), new Vector2(0f, 0.42f),
            new Vector2(1f, 0.65f), TextAnchor.MiddleCenter, FontStyle.Normal);
        progressText = MakeText("Percentage", loadingGroup.transform, "0%", 20,
            Color.white, new Vector2(0f, 0.20f), new Vector2(1f, 0.39f),
            TextAnchor.MiddleCenter, FontStyle.Bold);

        var track = MakeImage("Progress track", loadingGroup.transform,
            new Color(0.17f, 0.20f, 0.31f, 0.95f), new Vector2(0.04f, 0.08f),
            new Vector2(0.96f, 0.15f));
        progressFill = MakeImage("Progress fill", track.transform,
            new Color(0.66f, 0.72f, 1f, 1f), Vector2.zero, new Vector2(0f, 1f));
        progressFill.rectTransform.anchorMin = Vector2.zero;
        progressFill.rectTransform.anchorMax = new Vector2(0f, 1f);
        progressFill.rectTransform.pivot = new Vector2(0f, 0.5f);
        progressFill.rectTransform.sizeDelta = Vector2.zero;
        progressFill.type = Image.Type.Sliced;

        menuGroup = new GameObject("Main Menu Group", typeof(RectTransform));
        menuGroup.transform.SetParent(root, false);
        Stretch(menuGroup.GetComponent<RectTransform>(), new Vector2(0.12f, 0.08f),
            new Vector2(0.88f, 0.34f));
        menuGroup.SetActive(false);

        playButton = MakeButton(menuGroup.transform, "ИГРАТЬ",
            new Vector2(0.05f, 0.62f), new Vector2(0.95f, 0.90f), OnPlay);
        MakeButton(menuGroup.transform, "НАСТРОЙКИ",
            new Vector2(0.05f, 0.32f), new Vector2(0.95f, 0.56f), OnSettings);
        MakeButton(menuGroup.transform, "ВЫХОД",
            new Vector2(0.05f, 0.03f), new Vector2(0.95f, 0.27f), OnExit);

        MakeText("Footer", root, "ДВА ПУТНИКА. ОДНА СУДЬБА.", 15,
            new Color(0.58f, 0.64f, 0.79f, 0.72f), new Vector2(0.08f, 0.015f),
            new Vector2(0.92f, 0.05f), TextAnchor.MiddleCenter, FontStyle.Normal);
    }

    private IEnumerator LoadingSequence()
    {
        elapsed = 0f;
        while (elapsed < LoadDuration)
        {
            elapsed += Time.unscaledDeltaTime;
            float raw = Mathf.Clamp01(elapsed / LoadDuration);
            float eased = 1f - Mathf.Pow(1f - raw, 3f);
            SetProgress(eased);
            int stage = Mathf.Min(stages.Length - 1, Mathf.FloorToInt(raw * stages.Length));
            statusText.text = stages[stage];
            yield return null;
        }

        SetProgress(1f);
        statusText.text = "ЭТЕРИЯ ГОТОВА К ПУТЕШЕСТВИЮ";
        yield return new WaitForSecondsRealtime(0.55f);
        loadingGroup.SetActive(false);
        menuGroup.SetActive(true);
        finished = true;
    }

    private void SetProgress(float value)
    {
        if (progressFill != null)
            progressFill.rectTransform.anchorMax = new Vector2(Mathf.Clamp01(value), 1f);
        if (progressText != null)
            progressText.text = Mathf.RoundToInt(value * 100f) + "%";
    }

    private void OnPlay()
    {
        if (menuGroup != null) menuGroup.SetActive(false);
        if (loadingGroup != null) loadingGroup.SetActive(false);
        EternityGameWorld.StartWorld(canvas.gameObject);
    }

    private void OnSettings()
    {
        ShowNotice("НАСТРОЙКИ",
            "Настройки графики, звука и управления появятся в следующей версии.");
    }

    private void OnExit()
    {
        Application.Quit();
    }

    private void ShowNotice(string title, string message)
    {
        var overlay = new GameObject("Notice Overlay", typeof(RectTransform), typeof(Image));
        overlay.transform.SetParent(root, false);
        Stretch(overlay.GetComponent<RectTransform>(), Vector2.zero, Vector2.one);
        overlay.GetComponent<Image>().color = new Color(0.015f, 0.02f, 0.05f, 0.88f);

        var panel = MakePanel("Notice panel", overlay.transform,
            new Color(0.10f, 0.13f, 0.23f, 1f), new Vector2(0.08f, 0.35f),
            new Vector2(0.92f, 0.65f));
        MakeText("Notice title", panel.transform, title, 25, Color.white,
            new Vector2(0.05f, 0.60f), new Vector2(0.95f, 0.91f),
            TextAnchor.MiddleCenter, FontStyle.Bold);
        MakeText("Notice body", panel.transform, message, 17,
            new Color(0.76f, 0.80f, 0.9f, 1f), new Vector2(0.08f, 0.28f),
            new Vector2(0.92f, 0.60f), TextAnchor.MiddleCenter, FontStyle.Normal);
        MakeButton(panel.transform, "ПОНЯТНО", new Vector2(0.22f, 0.06f),
            new Vector2(0.78f, 0.25f), () => Destroy(overlay));
    }

    private Image MakePanel(string name, Transform parent, Color color, Vector2 min, Vector2 max)
    {
        var image = MakeImage(name, parent, color, min, max);
        return image;
    }

    private Image MakeImage(string name, Transform parent, Color color, Vector2 min, Vector2 max)
    {
        var go = new GameObject(name, typeof(RectTransform), typeof(Image));
        go.transform.SetParent(parent, false);
        var rect = go.GetComponent<RectTransform>();
        Stretch(rect, min, max);
        var image = go.GetComponent<Image>();
        image.color = color;
        return image;
    }

    private Text MakeText(string name, Transform parent, string value, int size, Color color,
        Vector2 min, Vector2 max, TextAnchor alignment, FontStyle style)
    {
        var go = new GameObject(name, typeof(RectTransform), typeof(Text));
        go.transform.SetParent(parent, false);
        Stretch(go.GetComponent<RectTransform>(), min, max);
        var text = go.GetComponent<Text>();
        text.font = Resources.GetBuiltinResource<Font>("Arial.ttf");
        text.text = value;
        text.fontSize = size;
        text.color = color;
        text.alignment = alignment;
        text.fontStyle = style;
        text.horizontalOverflow = HorizontalWrapMode.Wrap;
        text.verticalOverflow = VerticalWrapMode.Overflow;
        text.raycastTarget = false;
        return text;
    }

    private Button MakeButton(Transform parent, string label, Vector2 min, Vector2 max,
        UnityEngine.Events.UnityAction action)
    {
        var image = MakeImage(label + " Button", parent,
            new Color(0.23f, 0.28f, 0.43f, 0.94f), min, max);
        var button = image.gameObject.AddComponent<Button>();
        var colors = button.colors;
        colors.normalColor = new Color(0.78f, 0.83f, 1f, 1f);
        colors.highlightedColor = new Color(0.95f, 0.96f, 1f, 1f);
        colors.pressedColor = new Color(0.58f, 0.66f, 0.9f, 1f);
        colors.selectedColor = colors.highlightedColor;
        colors.fadeDuration = 0.18f;
        button.colors = colors;
        button.onClick.AddListener(action);

        MakeText(label + " Label", image.transform, label, 23,
            new Color(0.08f, 0.10f, 0.18f, 1f), Vector2.zero, Vector2.one,
            TextAnchor.MiddleCenter, FontStyle.Bold);
        return button;
    }

    private void AddRing(Transform parent, Vector2 center, float diameter, float thickness, Color color)
    {
        var ring = MakeImage("Arc ornament", parent, color, center, center);
        ring.rectTransform.sizeDelta = new Vector2(diameter, diameter);
        ring.sprite = CreateRingSprite();
        ring.type = Image.Type.Simple;
        ring.preserveAspect = true;
        ring.raycastTarget = false;
    }

    private Sprite CreateRingSprite()
    {
        const int size = 128;
        var tex = new Texture2D(size, size, TextureFormat.RGBA32, false);
        tex.wrapMode = TextureWrapMode.Clamp;
        var pixels = new Color[size * size];
        for (int y = 0; y < size; y++)
        for (int x = 0; x < size; x++)
        {
            float d = Vector2.Distance(new Vector2(x, y), new Vector2(size / 2f, size / 2f));
            float alpha = Mathf.Clamp01(1f - Mathf.Abs(d - 59f) / 2.4f);
            pixels[y * size + x] = new Color(1f, 1f, 1f, alpha);
        }
        tex.SetPixels(pixels);
        tex.Apply();
        return Sprite.Create(tex, new Rect(0, 0, size, size), new Vector2(0.5f, 0.5f));
    }

    private static void Stretch(RectTransform rect, Vector2 min, Vector2 max)
    {
        rect.anchorMin = min;
        rect.anchorMax = max;
        rect.offsetMin = Vector2.zero;
        rect.offsetMax = Vector2.zero;
        rect.localScale = Vector3.one;
    }
}