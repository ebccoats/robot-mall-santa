# How the dialogue and the chat API fit together

A typed line starts in `dialogue/text_input.gd`, goes through the `DialogueManager` autoload, and either shows up locally or is sent to `web/api/chat.js` and typed out when the reply comes back.

```
Send button
  -> text_input.gd
  -> DialogueManager.ask()
       use_gemini off: start_dialog() shows your line
       use_gemini on:  POST /api/chat
                         -> api/chat.js
                         -> Gemini
                         <- { "text": "..." }
                       _show_line() spawns a TextBox
  -> text_box.gd types the reply one character at a time
```

Right-click never hits the API. `dialogue/dialog_test.gd` calls `start_dialog()` with three fixed strings.

`DialogueManager` is an autoload, so any script can call `DialogueManager.ask(...)` without holding a node reference. The script is registered in `project.godot`.

## The send button

`dialogue/text_input.gd` sits on the input scene. In `_ready` it connects the Button's `pressed` signal to one function. Godot calls that function when you click Send.

```gdscript
func _on_textEdit_text_entered() -> void:
	var line := text_edit.text.strip_edges()
	if line == "":
		return

	label.text = "you said:" + text_edit.text
	text_edit.text = ""
	DialogueManager.ask(line, Vector2(530, 160))
```

`strip_edges()` removes spaces at both ends. An empty field returns immediately, so the bubble does not open and no request goes out. The label under the field is set to what you typed, then the field is cleared. `ask` gets that line and a position.

`Vector2(530, 160)` is the top-left corner of the bubble, in world pixels. It matches the `DialogTest` node in `main.tscn`. The input scene does not know where a character is standing. It always opens the bubble at that spot.

**Submit when the user presses Enter in the TextEdit.**

- Pro: Send and Enter do the same thing, which is what people expect from a chat box.
- Con: A multi-line `TextEdit` already uses Enter for a new line, so you would have to pick another key or switch the node to a single-line `LineEdit`.

**Pass a node position instead of `Vector2(530, 160)`.**

- Pro: Moving the speaker in the scene moves the bubble with it.
- Con: The input script has to know which node is speaking. A fixed vector is simpler while there is only one spot.

## Local dialogue

`start_dialog` is the path that does not touch the network. Right-click uses it. So does `ask` when `use_gemini` is false.

```gdscript
func start_dialog(position: Vector2, lines: Array[String]) -> void:
	if is_dialog_active:
		return

	dialog_lines = lines
	text_box_position = position
	_show_text_box()

	is_dialog_active = true
```

If a bubble is already up, the call does nothing. Otherwise it stores the lines and the position, shows line 0, and marks dialogue as active.

`is_dialog_active = true` runs after `_show_text_box()`, and `_show_text_box()` calls `display_text()`. `display_text()` hits `await` and pauses itself. `start_dialog` does not await it, so `start_dialog` finishes on the same frame. The flag is true before the first character is on screen.

```gdscript
func _show_text_box() -> void:
	text_box = text_box_scene.instantiate()
	text_box.finished_displaying.connect(_on_text_box_finished_displaying)
	get_tree().root.add_child(text_box)
	text_box.global_position = text_box_position
	text_box.display_text(dialog_lines[current_line_index])
	can_advance_line = false
```

`preload` at the top of the script loads `text_box.tscn` when the autoload starts. `instantiate()` makes a new copy. The copy is added to the window root, so the camera and the input box do not move it when they move. `finished_displaying` fires when the last character has been shown. Until then, `can_advance_line` is false and a right-click will not skip ahead.

```gdscript
func _unhandled_input(event: InputEvent) -> void:
	if (
		event.is_action_pressed("secondary_click") &&
		is_dialog_active &&
		can_advance_line
	):
		text_box.queue_free()
		current_line_index += 1
		if current_line_index >= dialog_lines.size():
			is_dialog_active = false
			current_line_index = 0
			return
		_show_text_box()
```

`_unhandled_input` only sees clicks that no other control consumed. Right-click frees the current bubble, moves to the next string, and shows it. Past the last string, the flags reset and the function returns without opening another box. `queue_free()` deletes the node at the end of the frame, so the node is still valid for the rest of this function.

`dialogue/dialog_test.gd` is the scene node that calls this path:

```gdscript
const lines: Array[String] = [
	"Here's a test!",
	"This text should appear in the text bubble...",
	"hello world or whatever!"
]

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("secondary_click"):
		DialogueManager.start_dialog(global_position, lines)
```

This uses `_input`, which runs before `_unhandled_input`. One right-click both starts the three lines and, if a bubble is already finished, also advances it. The node's `global_position` is `(530, 160)` in `main.tscn`.

**Store the lines in a JSON file or a Godot resource.**

- Pro: You can edit the lines without opening the script, and a longer conversation does not live in `dialog_test.gd`.
- Con: You need a loader and a small file format before a single test line will show up.

**Advance with a key as well as right-click.**

- Pro: The same action works on a keyboard build and a web build where right-click is awkward.
- Con: That key has to be ignored while the `TextEdit` is focused, or typing it would also dismiss the bubble.

## Asking Gemini

`use_gemini` is a normal variable set to `true` at the top of `dialogue_manager.gd`. It is not an `@export`, so the Inspector has no checkbox. Flip it in the script.

```gdscript
func ask(line: String, position: Vector2) -> void:
	if not use_gemini:
		start_dialog(position, [line])
		return
	if waiting:
		return
	waiting = true
	_show_line("...", position)

	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_chat_completed.bind(line, position, http))
	var body := JSON.stringify({ "message": line, "history": history })
	var err := http.request(
		_chat_url(),
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		body
	)

	if err != OK:
		waiting = false
		http.queue_free()
		_show_line("Could not send that.", position)
```

With the flag off, `ask` shows the typed line in the bubble and returns. The line is wrapped in a one-element array because `start_dialog` always takes a list.

With the flag on, `waiting` blocks a second click while the first request is still out. The bubble shows `...` immediately, because the HTTP call has not returned yet. `HTTPRequest` is a node, so it has to be in the tree to run. It is parented to the autoload. `request_completed` passes the result into `_on_chat_completed`, and `bind` adds the original line, the bubble position, and the request node onto the end of that call.

`request()` returns an error code for local failures, such as a bad URL. It does not wait for Gemini. `OK` means Godot accepted the call. The response arrives later, on the signal.

The Gemini API key is not in this file. The web export can be downloaded by anyone who opens the game, so a key stored in the Godot project would ship with it. `api/chat.js` reads the key from the host instead.

```gdscript
func _show_line(line: String, position: Vector2) -> void:
	if is_instance_valid(text_box):
		text_box.queue_free()

	is_dialog_active = false
	current_line_index = 0
	start_dialog(position, [line])
```

`_show_line` frees the current bubble, sets `is_dialog_active` back to false, and starts a new one-line dialogue. `start_dialog` returns immediately when that flag is true. The `...` bubble is still active when the reply arrives, so skipping the reset would drop the reply.

**Call Gemini from Godot and put the key in the project.**

- Pro: There is no `/api/chat` function to deploy. The game talks to Google directly.
- Con: The key is inside the exported game. Anyone can copy it and spend the quota.

**Keep one text box alive and change its text.**

- Pro: You skip `queue_free` and the `is_dialog_active` reset. The same node shows `...` and then the reply.
- Con: `display_text` does not reset `letter_index` or the measured width. Calling it again on the same node continues from the previous reply unless you add that reset.

## The URL and the reply

```gdscript
func _chat_url() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("window.location.origin", true)) + "/api/chat"
	return "http://127.0.0.1:3000/api/chat"
```

An exported web build runs in the browser. `window.location.origin` is the site the page was loaded from, such as `https://something.vercel.app` or `http://127.0.0.1:3000` while `vercel dev` is running. The request stays on that host, so the browser does not treat it as a cross-origin call.

Pressing F5 in the editor runs a desktop build. That build has no page origin, so this function returns `http://127.0.0.1:3000/api/chat`. Port 3000 is where `vercel dev` listens. Nothing answers there unless that dev server is already running.

```gdscript
func _on_chat_completed(result, response_code, _headers, body, line: String, position: Vector2, http: HTTPRequest) -> void:
	http.queue_free()
	waiting = false
	var reply := "The request failed (%s)." % response_code
	var parsed = JSON.parse_string(body.get_string_from_utf8())

	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200 and typeof(parsed) == TYPE_DICTIONARY:
		reply = str(parsed.get("text", reply))
		history.append({ "role": "user", "text": line })
		history.append({ "role": "model", "text": reply })

		if history.size() > 8:
			history = history.slice(history.size() - 8)

	elif typeof(parsed) == TYPE_DICTIONARY and parsed.has("error"):
		reply = str(parsed["error"])

	_show_line(reply, position)
```

The first three arguments come from `HTTPRequest`. The last three were added with `bind`. The request node is freed either way, and `waiting` is cleared so the next Send works.

`body` is bytes. `get_string_from_utf8()` turns it into text, and `JSON.parse_string` turns that text into a Dictionary or returns null. A real reply looks like `{ "text": "Ho ho ho." }`. A failure from `chat.js` looks like `{ "error": "..." }` with a status other than 200.

On success, the player's line and the reply are both appended to `history`. Gemini's API calls the assistant role `"model"`, so the reply is stored with that role and sent back that way on the next request. After 8 entries (4 exchanges), `slice` keeps the newest ones.

Those two branches are the only places `reply` gets replaced. If the connection drops, `parsed` is null and the bubble shows `The request failed (0).`, or whatever status Godot reported.

**One exported URL used by both the editor and the web build.**

- Pro: The editor can point at localhost or at the deployed site by changing one exported value.
- Con: A URL baked into the web build is wrong for one of the two runs. Localhost fails on the deployed site. The deployed URL fails when you press F5.

**Send no history.**

- Pro: Each request is smaller, and a weird earlier reply cannot steer the next one.
- Con: Gemini cannot tell that the new line is a follow-up. Every Send starts a fresh conversation.

## The speech bubble

`dialogue/text_box.gd` is the scene `DialogueManager` instantiates. The root is a `MarginContainer`. The label the player reads is `$MarginContainer/Label`. A `Timer` spaces out the characters.

```gdscript
func display_text(text_to_display: String) -> void:
	text = text_to_display
	var anchor := global_position
	var authored_height := size.y
	modulate.a = 0
	label.text = text_to_display

	await get_tree().process_frame
	custom_minimum_size.x = min(size.x, MAX_WIDTH)

	if size.x > MAX_WIDTH:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		await get_tree().process_frame

	global_position = anchor
	label.text = ""
	custom_minimum_size.y = authored_height
	size = Vector2(custom_minimum_size.x, authored_height)
	await get_tree().process_frame

	modulate.a = 1
	_display_letter()
```

`modulate.a = 0` hides the box while the full reply is sitting in the label. Godot needs a frame to recompute a control's size after the text changes, so the function waits with `await get_tree().process_frame`. That wait always resumes. `await resized` would resume only when the size actually changes, and a short line often does not change it, which left the box invisible.

`authored_height` is saved before that wait. On a fresh instance it is the height from `text_box.tscn` (the root is 40 pixels tall). `MAX_WIDTH` is 256. Wider text turns autowrap on, and `custom_minimum_size.x` stays at 256, so later lines wrap at that width. The label is then cleared and `size.y` is set back to `authored_height`. The box becomes visible, and `_display_letter` adds the first character.

After the waits, `global_position` is set back to the value saved at the start of the function. That value is the position `DialogueManager` assigned.

```gdscript
func _display_letter() -> void:
	label.text += text[letter_index]
	letter_index += 1
	if letter_index >= text.length():
		finished_displaying.emit()
		return

	match text[letter_index]:
		"!", ".", ",", "?":
			timer.start(punctuation_time)
		" ":
			timer.start(space_time)
		_:
			timer.start(letter_time)
```

Each timer tick appends one character. The delay comes from the character just added: 0.2s after punctuation, 0.06s after a space, 0.03s otherwise. After the last character, the signal fires and `DialogueManager` sets `can_advance_line`.

The height is not updated here. A reply that wraps stays inside the starting height unless something else changes `size.y`. `_one_line_height()` is still in the file and nothing calls it. It would return the font height plus the label's top and bottom theme margins.

**Show the whole reply at once.**

- Pro: `display_text` can set `label.text` and return. There is no timer and no hidden measurement frame.
- Con: You lose the pause on punctuation, and a long reply appears in a single frame.

**Leave the box at a fixed size and turn autowrap on from the start.**

- Pro: You can delete the measure step, the invisible frame, and the width cap. The label wraps inside whatever rectangle the scene has.
- Con: A short reply sits in a full-width box, and a reply longer than that rectangle spills out or gets clipped.

## `web/api/chat.js`

Vercel turns `web/api/chat.js` into `POST /api/chat` on the same project that serves the exported game. The file has to live in that folder because the Vercel project is linked inside `web/`. A function at the repo root would belong to a different project.

```javascript
export default async function handler(req, res) {
    if (req.method !== "POST") {
        res.status(405).json({ error: "POST only" })
        return
    }

    const apiKey = process.env.GEMINI_API_KEY
    if (!apiKey) {
        res.status(500).json({ error: "GEMINI_API_KEY is not set" })
        return
    }
```

Anything other than POST gets 405. The key comes from the environment Vercel injects, or from `web/.env.local` when you run `vercel dev`. `web/.gitignore` lists `.env*`, so the local file is not uploaded. A deployed build only sees the key if it was added with `vercel env add` and the project was deployed again afterward. A missing key returns 500, and the bubble prints that error string.

```javascript
    const message = String(req.body?.message ?? "").slice(0, 500).trim()
    if (!message) {
        res.status(400).json({ error: "Empty message" })
        return
    }

    const history = Array.isArray(req.body?.history) ? req.body.history.slice(-8) : []
    const contents = []
    for (const turn of history) {
        const text = String(turn?.text ?? "").slice(0, 500).trim()
        if (!text) continue
        contents.push({
            role: turn?.role === "model" ? "model" : "user",
            parts: [{ text }],
        })
    }
    contents.push({ role: "user", parts: [{ text: message }] })
```

`req.body` is the JSON Godot sent. `?.` stops the lookup if `message` is missing, and `?? ""` turns that into an empty string. The message is cut at 500 characters. History is cut again at 8 entries, which Godot also does before sending. Each turn is rebuilt as `{ role, parts: [{ text }] }`, which is the shape Gemini's `contents` field takes. Any role other than `"model"` is sent as `"user"`. The new message is appended after those turns.

```javascript
    const model = "gemini-3.5-flash-lite"
    const response = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
            method: "POST",
            headers: {
                "Content-Type": "application/json",
                "x-goog-api-key": apiKey,
            },
            body: JSON.stringify({
                systemInstruction: {
                    parts: [{
                        text: "You are a character in a small pixel game, robot Santa Claus copies of whom have been deployed to all the malls. Reply in two short sentences.",
                    }],
                },
                contents,
            }),
        }
    )
```

`fetch` waits for Google. The model id is in the URL. The key goes in the `x-goog-api-key` header, so a log of the URL does not contain it. `systemInstruction` is sent on every request and is separate from `contents`. `contents` is the list of user and model turns.

```javascript
    const data = await response.json()
    const text = data?.candidates?.[0]?.content?.parts?.map((part) => part.text ?? "").join("") ?? ""

    if (!response.ok || !text) {
        const reason = data?.error?.message || "No reply"
        res.status(502).json({ error: reason })
        return
    }

    res.status(200).json({ text })
```

A successful Gemini body has `candidates[0].content.parts`, and each part can hold a string. Those strings are joined into the single `text` field Godot reads. A bad status, or a body with no text, becomes 502 and `{ error }`. `_on_chat_completed` looks for that `error` key and puts it in the bubble.

**Put the key in the Godot project and skip this file.**

- Pro: The desktop build can call Gemini without `vercel dev` running.
- Con: The web export includes the project files the game was packed with. The key would be in that download.

**Host the function somewhere other than the game's domain.**

- Pro: The game project and the API can be deployed on different accounts.
- Con: The browser build would be calling another origin. That host has to send CORS headers, and the web export has to be allowed to read the response.
