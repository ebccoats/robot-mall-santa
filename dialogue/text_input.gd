extends Node2D

@onready var text_edit: TextEdit = $TextEdit
@onready var label: Label = $Label
@onready var button: Button = $Button

@export var speech_bubble_target_node: Control

# Must be kept on node as member variable or Godot will garbage collect it
var _js_submit_cb: JavaScriptObject


func _ready() -> void:
	button.pressed.connect(_on_textEdit_text_entered)
	if OS.has_feature("web"):
		_setup_web_input()

func _exit_tree() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("const f = document.getElementById('santa-chat-form'); f?._abort?.abort(); f?.remove();", true)


func _input(event: InputEvent) -> void:
	if Input.is_action_just_released("enter_text"):
		_on_textEdit_text_entered()


func _on_textEdit_text_entered() -> void:
	var line := text_edit.text.strip_edges()
	if line == "":
		return

	label.text = "you said:" + text_edit.text
	text_edit.text = ""
	DialogueManager.ask(line, speech_bubble_target_node)

func _setup_web_input() -> void:
	# hide in-canvas controls on web
	text_edit.hide()
	button.hide()

	# expose gdscript callback to window.godotSubmitChat
	_js_submit_cb = JavaScriptBridge.create_callback(_on_web_submit)
	var window := JavaScriptBridge.get_interface("window")
	window.godotSubmitChat = _js_submit_cb

	JavaScriptBridge.eval("""
		(function () {
			if (document.getElementById('santa-chat-form')) return;

			const vk = navigator.virtualKeyboard;
			let useVirtualKeyboard = false;
			if (vk && 'overlaysContent' in vk) {
				try {
					vk.overlaysContent = true;
					useVirtualKeyboard = true;
				} catch (_err) {
					useVirtualKeyboard = false;
				}
			}

			const form = document.createElement('form');
			form.id = 'santa-chat-form';
			form.style.cssText = `
				position: fixed; left: 0; right: 0; bottom: 0; z-index: 100;
				display: flex; gap: 8px; padding: 10px;
				padding-bottom: calc(10px + env(safe-area-inset-bottom, 0px));
				background: rgba(0, 0, 0, 0.75);
				touch-action: auto; pointer-events: auto;
				will-change: transform;
				${useVirtualKeyboard
					? 'transform: translate3d(0, calc(-1 * max(0px, env(keyboard-inset-height, 0px) - env(safe-area-inset-bottom, 0px))), 0);'
					: 'transform: translate3d(0, 0, 0); transition: transform 0.25s cubic-bezier(0.22, 1, 0.36, 1);'
				}
			`;

			const input = document.createElement('input');
			input.type = 'text';
			input.placeholder = 'Talk to Robot Santa';
			input.autocomplete = 'off';
			input.style.cssText = `
				flex: 1; font-size: 16px; padding: 10px 12px;
				border-radius: 6px; border: 1px solid #555;
				background: #1e1e1e; color: #fff;
			`;

			const btn = document.createElement('button');
			btn.type = 'submit';
			btn.textContent = 'Send';
			btn.style.cssText = `
				font-size: 16px; padding: 10px 16px;
				border-radius: 6px; border: none;
				background: #c62828; color: #fff; cursor: pointer;
			`;

			// stop taps and keystrokes from bubbling up to Godot canvas
			for (const evt of ['keydown', 'keyup', 'keypress', 'mousedown', 'pointerdown', 'touchstart']) {
				form.addEventListener(evt, (e) => e.stopPropagation());
			}

			form.addEventListener('submit', (e) => {
				e.preventDefault();
				const text = input.value.trim();
				if (!text) return;
				input.value = '';
				input.blur(); // dismiss mobile keyboard after sending
				if (window.godotSubmitChat) window.godotSubmitChat(text);
			});

			form.append(input, btn);
			document.body.appendChild(form);

			const ac = new AbortController();
			form._abort = ac;

			if (!useVirtualKeyboard) {
				let rafId = 0;
				let lastShift = 0;

				const applyPosition = () => {
					rafId = 0;
					const vv = window.visualViewport;
					if (!vv) return;
					if (window.scrollY !== 0 || window.scrollX !== 0) {
						window.scrollTo(0, 0);
					}
					const keyboardInset = Math.max(0, window.innerHeight - (vv.height + vv.offsetTop));
					const safeBottom = Math.max(0, (parseFloat(getComputedStyle(form).paddingBottom) || 10) - 10);
					const shift = keyboardInset > 0 ? Math.max(0, keyboardInset - safeBottom) : 0;
					if (Math.abs(shift - lastShift) < 0.5) return;
					lastShift = shift;
					form.style.transform = `translate3d(0, ${-shift}px, 0)`;
				};

				const schedulePosition = () => {
					if (!rafId) {
						rafId = window.requestAnimationFrame(applyPosition);
					}
				};

				ac.signal.addEventListener('abort', () => {
					if (rafId) window.cancelAnimationFrame(rafId);
				});

				window.visualViewport?.addEventListener('resize', schedulePosition, { signal: ac.signal });
				window.visualViewport?.addEventListener('scroll', schedulePosition, { signal: ac.signal });
				input.addEventListener('focus', () => {
					window.scrollTo(0, 0);
					schedulePosition();
				}, { signal: ac.signal });
				input.addEventListener('blur', () => {
					window.scrollTo(0, 0);
					schedulePosition();
				}, { signal: ac.signal });
			}

		})();
	""", true)


# Javascriptbridge always passes JS arguments as a single Array
func _on_web_submit(args: Array) -> void:
	if args.is_empty():
		return
	var line := str(args[0]).strip_edges()
	if line == "":
		return

	label.text = "you said: " + line
	DialogueManager.ask(line, speech_bubble_target_node)
