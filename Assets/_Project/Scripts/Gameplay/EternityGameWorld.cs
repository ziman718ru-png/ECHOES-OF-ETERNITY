using UnityEngine;
using UnityEngine.UI;
using UnityEngine.EventSystems;

/// <summary>
/// First playable offline Android test area. Lightweight procedural low-poly scene.
/// Left half of screen moves; right half looks around; Attack button hits nearby targets.
/// </summary>
public sealed class EternityGameWorld : MonoBehaviour
{
    private CharacterController player;
    private Transform cameraPivot;
    private Text infoText;
    private Text hpText;
    private Vector2 moveTouchStart;
    private int moveFinger = -1;
    private int lookFinger = -1;
    private Vector2 lastLook;
    private float yaw;
    private float pitch;
    private float health = 100f;
    private float attackCooldown;
    private GameObject[] targets;

    public static void StartWorld(GameObject menuCanvas)
    {
        if (menuCanvas != null) menuCanvas.SetActive(false);
        var world = new GameObject("Eternity First Playable World");
        DontDestroyOnLoad(world);
        world.AddComponent<EternityGameWorld>();
    }

    private void Start()
    {
        Application.targetFrameRate = 60;
        BuildEnvironment();
        BuildPlayer();
        BuildHud();
    }

    private void Update()
    {
        if (player == null) return;
        HandleTouch();
        attackCooldown -= Time.deltaTime;

        float x = 0f, z = 0f;
        if (moveFinger >= 0)
        {
            Vector2 delta = (CurrentTouch(moveFinger) - moveTouchStart) / 85f;
            x = Mathf.Clamp(delta.x, -1f, 1f);
            z = Mathf.Clamp(delta.y, -1f, 1f);
        }

        Vector3 direction = transform.forward * z + transform.right * x;
        if (direction.sqrMagnitude > 1f) direction.Normalize();
        player.Move((direction * 4.2f + Vector3.down * 8f) * Time.deltaTime);

        if (Input.touchCount == 0 && Input.GetMouseButton(0))
        {
            x = Input.GetAxis("Horizontal");
            z = Input.GetAxis("Vertical");
            player.Move((transform.forward * z + transform.right * x) * 4.2f * Time.deltaTime);
        }

        if (hpText != null) hpText.text = "ЗДОРОВЬЕ  " + Mathf.CeilToInt(health) + " / 100";
    }

    private Vector2 CurrentTouch(int fingerId)
    {
        for (int i = 0; i < Input.touchCount; i++)
            if (Input.GetTouch(i).fingerId == fingerId) return Input.GetTouch(i).position;
        return moveTouchStart;
    }

    private void HandleTouch()
    {
        for (int i = 0; i < Input.touchCount; i++)
        {
            Touch t = Input.GetTouch(i);
            if (t.phase == TouchPhase.Began)
            {
                if (t.position.x < Screen.width * 0.48f && moveFinger < 0)
                {
                    moveFinger = t.fingerId;
                    moveTouchStart = t.position;
                }
                else if (t.position.x >= Screen.width * 0.48f && lookFinger < 0)
                {
                    lookFinger = t.fingerId;
                    lastLook = t.position;
                }
            }
            else if (t.phase == TouchPhase.Moved && t.fingerId == lookFinger)
            {
                Vector2 delta = t.position - lastLook;
                yaw += delta.x * 0.12f;
                pitch = Mathf.Clamp(pitch - delta.y * 0.10f, -65f, 65f);
                transform.rotation = Quaternion.Euler(0f, yaw, 0f);
                cameraPivot.localRotation = Quaternion.Euler(pitch, 0f, 0f);
                lastLook = t.position;
            }
            else if (t.phase == TouchPhase.Ended || t.phase == TouchPhase.Canceled)
            {
                if (t.fingerId == moveFinger) moveFinger = -1;
                if (t.fingerId == lookFinger) lookFinger = -1;
            }
        }
    }

    private void BuildEnvironment()
    {
        RenderSettings.ambientLight = new Color(0.52f, 0.56f, 0.66f);
        RenderSettings.fog = true;
        RenderSettings.fogColor = new Color(0.34f, 0.43f, 0.43f);
        RenderSettings.fogMode = FogMode.Exponential;
        RenderSettings.fogDensity = 0.012f;

        var light = new GameObject("Warm moonlight").AddComponent<Light>();
        light.type = LightType.Directional;
        light.intensity = 1.15f;
        light.color = new Color(0.78f, 0.84f, 1f);
        light.transform.rotation = Quaternion.Euler(48f, -32f, 0f);

        MakePrimitive(PrimitiveType.Plane, "Forest ground", new Vector3(0, -0.15f, 0),
            new Vector3(12, 1, 12), new Color(0.20f, 0.31f, 0.22f));

        for (int i = 0; i < 42; i++)
        {
            float angle = i * 2.399f;
            float radius = 5f + (i % 5) * 1.25f;
            Vector3 p = new Vector3(Mathf.Cos(angle) * radius, 0, Mathf.Sin(angle) * radius);
            if (p.magnitude < 4f) continue;
            MakePrimitive(PrimitiveType.Cylinder, "Tree trunk", p + Vector3.up,
                new Vector3(0.32f, 1.5f, 0.32f), new Color(0.25f, 0.16f, 0.11f));
            MakePrimitive(PrimitiveType.Sphere, "Tree crown", p + Vector3.up * 3f,
                new Vector3(2.0f, 2.3f, 2.0f), new Color(0.13f, 0.31f, 0.22f));
        }

        for (int i = 0; i < 20; i++)
        {
            float angle = i * 2.1f;
            Vector3 p = new Vector3(Mathf.Cos(angle) * (3f + i % 4),
                0.35f, Mathf.Sin(angle) * (3f + i % 4));
            MakePrimitive(PrimitiveType.Sphere, "Forest stone", p,
                Vector3.one * (0.35f + (i % 3) * 0.18f), new Color(0.34f, 0.37f, 0.40f));
        }

        var portal = MakePrimitive(PrimitiveType.Cylinder, "Ancient portal base",
            new Vector3(0, 0.12f, 9f), new Vector3(2.2f, 0.18f, 2.2f),
            new Color(0.30f, 0.25f, 0.48f));
        portal.transform.rotation = Quaternion.Euler(0, 0, 0);
        MakePrimitive(PrimitiveType.Cube, "Portal monolith left", new Vector3(-1.25f, 1.6f, 9f),
            new Vector3(0.25f, 3.2f, 0.35f), new Color(0.38f, 0.40f, 0.55f));
        MakePrimitive(PrimitiveType.Cube, "Portal monolith right", new Vector3(1.25f, 1.6f, 9f),
            new Vector3(0.25f, 3.2f, 0.35f), new Color(0.38f, 0.40f, 0.55f));

        targets = new GameObject[3];
        for (int i = 0; i < targets.Length; i++)
        {
            Vector3 p = new Vector3(-3f + i * 3f, 0.65f, 5f + (i % 2) * 2f);
            targets[i] = MakePrimitive(PrimitiveType.Capsule, "Training creature " + (i + 1),
                p, new Vector3(0.8f, 0.9f, 0.8f),
                i == 0 ? new Color(0.55f, 0.24f, 0.22f) : new Color(0.34f, 0.30f, 0.48f));
        }
    }

    private void BuildPlayer()
    {
        var playerObject = new GameObject("Player");
        playerObject.transform.position = new Vector3(0, 1.1f, -2f);
        player = playerObject.AddComponent<CharacterController>();
        player.height = 1.8f;
        player.radius = 0.35f;
        player.center = Vector3.zero;
        transform.SetPositionAndRotation(playerObject.transform.position, Quaternion.identity);
        playerObject.transform.SetParent(transform, true);

        var cameraObject = new GameObject("First Person Camera");
        cameraObject.tag = "MainCamera";
        cameraObject.transform.SetParent(playerObject.transform, false);
        cameraObject.transform.localPosition = new Vector3(0, 0.55f, 0);
        cameraPivot = cameraObject.transform;
        var camera = cameraObject.AddComponent<Camera>();
        camera.fieldOfView = 75f;
        camera.nearClipPlane = 0.05f;
        cameraObject.AddComponent<AudioListener>();
    }

    private void BuildHud()
    {
        var canvasObject = new GameObject("Gameplay HUD", typeof(Canvas), typeof(CanvasScaler), typeof(GraphicRaycaster));
        var canvas = canvasObject.GetComponent<Canvas>();
        canvas.renderMode = RenderMode.ScreenSpaceOverlay;
        var scaler = canvasObject.GetComponent<CanvasScaler>();
        scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
        scaler.referenceResolution = new Vector2(1080, 1920);
        scaler.matchWidthOrHeight = 0.5f;

        hpText = AddHudText(canvasObject.transform, "ЗДОРОВЬЕ  100 / 100", 23,
            new Vector2(0.04f, 0.91f), new Vector2(0.72f, 0.98f), TextAnchor.MiddleLeft);
        infoText = AddHudText(canvasObject.transform, "ЛЕС ЭТЕРИИ  •  ТЕСТОВАЯ ЗОНА", 18,
            new Vector2(0.04f, 0.86f), new Vector2(0.96f, 0.91f), TextAnchor.MiddleLeft);
        AddHudText(canvasObject.transform, "ЛЕВАЯ СТОРОНА — ДВИЖЕНИЕ   •   ПРАВАЯ — ОБЗОР",
            15, new Vector2(0.08f, 0.02f), new Vector2(0.92f, 0.07f), TextAnchor.MiddleCenter);
        MakeHudButton(canvasObject.transform, "УДАР", new Vector2(0.78f, 0.12f),
            new Vector2(0.96f, 0.22f), Attack);
    }

    private void Attack()
    {
        if (attackCooldown > 0f) return;
        attackCooldown = 0.55f;
        if (targets == null) return;
        Transform cam = Camera.main != null ? Camera.main.transform : null;
        if (cam == null) return;
        GameObject nearest = null;
        float best = 3.2f;
        foreach (var target in targets)
        {
            if (target == null) continue;
            Vector3 to = target.transform.position - cam.position;
            float distance = to.magnitude;
            if (distance < best && Vector3.Dot(cam.forward, to.normalized) > 0.35f)
            {
                best = distance;
                nearest = target;
            }
        }
        if (nearest != null)
        {
            Destroy(nearest);
            infoText.text = "ЦЕЛЬ ПОРАЖЕНА";
        }
        else infoText.text = "НИЧЕГО НЕ ПОПАЛО ПОД УДАР";
    }

    private GameObject MakePrimitive(PrimitiveType type, string name, Vector3 pos, Vector3 scale, Color color)
    {
        var obj = GameObject.CreatePrimitive(type);
        obj.name = name;
        obj.transform.position = pos;
        obj.transform.localScale = scale;
        var renderer = obj.GetComponent<Renderer>();
        Shader shader = Shader.Find("Universal Render Pipeline/Lit");
        if (shader == null) shader = Shader.Find("Standard");
        if (shader != null)
        {
            var material = new Material(shader);
            material.color = color;
            renderer.material = material;
        }
        return obj;
    }

    private Text AddHudText(Transform parent, string value, int size, Vector2 min,
        Vector2 max, TextAnchor anchor)
    {
        var go = new GameObject("HUD Text", typeof(RectTransform), typeof(Text));
        go.transform.SetParent(parent, false);
        var rect = go.GetComponent<RectTransform>();
        rect.anchorMin = min; rect.anchorMax = max;
        rect.offsetMin = Vector2.zero; rect.offsetMax = Vector2.zero;
        var text = go.GetComponent<Text>();
        text.font = Resources.GetBuiltinResource<Font>("Arial.ttf");
        text.text = value; text.fontSize = size;
        text.color = Color.white; text.alignment = anchor;
        text.fontStyle = FontStyle.Bold;
        text.horizontalOverflow = HorizontalWrapMode.Wrap;
        text.raycastTarget = false;
        return text;
    }

    private void MakeHudButton(Transform parent, string label, Vector2 min, Vector2 max,
        UnityEngine.Events.UnityAction action)
    {
        var go = new GameObject(label, typeof(RectTransform), typeof(Image), typeof(Button));
        go.transform.SetParent(parent, false);
        var rect = go.GetComponent<RectTransform>();
        rect.anchorMin = min; rect.anchorMax = max;
        rect.offsetMin = Vector2.zero; rect.offsetMax = Vector2.zero;
        go.GetComponent<Image>().color = new Color(0.68f, 0.73f, 0.94f, 0.88f);
        go.GetComponent<Button>().onClick.AddListener(action);
        var labelObject = new GameObject("Label", typeof(RectTransform), typeof(Text));
        labelObject.transform.SetParent(go.transform, false);
        var labelRect = labelObject.GetComponent<RectTransform>();
        labelRect.anchorMin = Vector2.zero; labelRect.anchorMax = Vector2.one;
        labelRect.offsetMin = Vector2.zero; labelRect.offsetMax = Vector2.zero;
        var text = labelObject.GetComponent<Text>();
        text.font = Resources.GetBuiltinResource<Font>("Arial.ttf");
        text.text = label; text.fontSize = 24; text.fontStyle = FontStyle.Bold;
        text.color = new Color(0.08f, 0.10f, 0.18f, 1f);
        text.alignment = TextAnchor.MiddleCenter;
        text.raycastTarget = false;
    }
}