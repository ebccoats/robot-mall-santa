# Sight Backend & Serving Profile Guide

`web/api/chat.js` serves Robot Mall Santa through Sight's **Field API** (`@cultured_computer/sight` `0.10.5`) instead of calling Gemini directly.

---

## 1. Add Your `SIGHT_API_KEY` (Local & Vercel)

Never commit API keys into git. `web/.env.local` is already gitignored.

### Local development (`web/.env.local`)
1. Copy the Sight API key string out of your local JSON file (for example, the `apiKey` / `key` / `SIGHT_API_KEY` field).
2. Open `web/.env.local` and add (replacing `GEMINI_API_KEY` once verified):

```bash
SIGHT_API_KEY=your_sight_api_key_here
SIGHT_PROFILE=robot-mall-santa
```

*(Optional: set `SIGHT_ENDPOINT=...` only if pointing at a non-default Sight API host. Default is `https://api.cultured.computer`.)*

### Vercel deployment
In the Vercel dashboard for the `web` project (**Settings → Environment Variables**):
1. Add `SIGHT_API_KEY` (all environments you deploy to).
2. Add `SIGHT_PROFILE` = `robot-mall-santa`.
3. Remove `GEMINI_API_KEY` after verifying the Sight deployment works.
4. Redeploy from `web/` (or trigger a redeploy in Vercel) so the new env vars take effect.

---

## 2. Create or Update the `robot-mall-santa` Serving Profile

The starter scene lives in `sight/robot-mall-santa.scene.json` (matching `emma-character-workbench`'s `openai/gpt-5-mini`, `temperature: 0.7`, `reader: "jev-latest"`, `replyCheck: "off"`, and default Sight safeguards, with `idleMinutes: 2`, `turnsPerConversation: 50`, `conversationsPerDay: 100`).

First install `web/` dependencies (once):
```bash
npm --prefix web install
```

Dry-run first (validates the scene and limits against Sight without saving):
```bash
npm --prefix web run publish-profile:dry-run
```

Create (or update) the live profile:
```bash
npm --prefix web run publish-profile
```

Check the live profile's version, runtime, limits, and connection status at any time:
```bash
npm --prefix web run profile-status
```

---

## 3. Switch Which Serving Profile the Project Points At

The backend always reads the profile name from the server-side `SIGHT_PROFILE` environment variable (clients cannot override it).

### Pointing at a different existing Sight profile
- **Locally**: edit `SIGHT_PROFILE=<new-profile-name>` in `web/.env.local` and restart `vercel dev`.
- **On Vercel**: change `SIGHT_PROFILE` in **Settings → Environment Variables** and redeploy.

> **Do not point the live game at `lab-emma-character-parent` or `lab-emma-character-candidate`.** Those profiles are reserved for `emma-character-workbench` trials, and an interrupted live conversation can block trial runs until the profile's idle timeout expires.

### Promoting a scene from `emma-character-workbench`
When you finish iterating a character in `~/04_CODE/02_work/emma-character-workbench/character.scene.json`, you can publish it straight to `robot-mall-santa` (or any other serving profile name) without copying files manually:

```bash
# Dry-run first
node web/scripts/publish-profile.mjs \
  --profile robot-mall-santa \
  --scene ~/04_CODE/02_work/emma-character-workbench/character.scene.json \
  --dry-run

# Publish to Sight (uses the profile's current ETag automatically)
node web/scripts/publish-profile.mjs \
  --profile robot-mall-santa \
  --scene ~/04_CODE/02_work/emma-character-workbench/character.scene.json
```

You can also override limits on the same command:
```bash
node web/scripts/publish-profile.mjs \
  --profile my-other-santa \
  --idle-minutes 2 \
  --turns 50 \
  --conversations-per-day 100
```

---

## 4. Hooking Into `DialogueManager.conversation_reset` in Godot

`dialogue/dialogue_manager.gd` emits `conversation_reset(reason: String)` whenever Sight expires/ends a conversation or a reset is triggered manually.

- **`idle` / `turn_cap`**: `web/api/chat.js` automatically starts a fresh Sight conversation, delivers the player's message to it, and returns the new reply alongside `reset: true`. Godot emits `conversation_reset("idle")` or `conversation_reset("turn_cap")` right before showing Santa's new reply.
- **`ended` / `floor` / `failed`**: Scene-authored or terminal endings are **not** silently bypassed. Godot emits `conversation_reset(reason)` and generates a fresh `conversation_id` for the next message.
- **`manual`**: Emitted when your code calls `DialogueManager.reset_conversation()`.

Example listener (similar to `santa-talk.gd`):
```gdscript
func _ready() -> void:
	DialogueManager.conversation_reset.connect(_on_conversation_reset)

func _on_conversation_reset(reason: String) -> void:
	# Play reboot animation / reset Santa state here
	print("Santa reset due to: ", reason)
```

---

## 5. Local Testing & Deploying

1. Start the local Vercel backend from `web/`:
   ```bash
   cd web
   vercel dev
   ```
2. Run the project in Godot Desktop — `DialogueManager` calls `http://127.0.0.1:3000/api/chat`.
3. After any GDScript change (including this migration), re-export the **Web** preset in Godot so `web/index.pck` updates before deploying `web/` to Vercel.

---

## 6. Pre-Public Launch Checklist

Before opening the Vercel URL to the public:
1. **Swap to a budgeted / production-scoped `SIGHT_API_KEY`**: replace the operator-funded workbench App key in Vercel env vars with a serve-only key backed by a budgeted OpenRouter connection.
2. **Lock down `ALLOWED_ORIGIN`**: set `ALLOWED_ORIGIN=https://<your-vercel-domain>` in Vercel env vars so random third-party browser pages cannot call `/api/chat`.
3. **Add a Vercel Firewall rate limit**: in Vercel (**Firewall → Rules**), add a per-IP rate-limiting rule on `/api/chat`, then turn off Vercel Deployment Protection when ready to open access.
4. **Review Sight profile caps**: adjust `--conversations-per-day` (and `--idle-minutes` / `--turns` if needed) via `publish-profile.mjs` to match expected public traffic.
