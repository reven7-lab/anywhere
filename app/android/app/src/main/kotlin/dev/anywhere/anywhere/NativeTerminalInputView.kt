package dev.anywhere.anywhere

import android.content.Context
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputConnectionWrapper
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Optional Android `PlatformView` fallback wrapping an invisible `EditText` / `InputConnection`
 * forwarding real Android IME `commitText`, `setComposingText`, `deleteSurroundingText`, and
 * `sendKeyEvent` to Dart over `dev.anywhere/terminal_input`.
 */
class NativeTerminalInputFactory(
    messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE), MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private var activeView: NativeTerminalInputPlatformView? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view = NativeTerminalInputPlatformView(context, channel)
        activeView = view
        return view
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "focus" -> {
                activeView?.focusInput()
                result.success(null)
            }
            "unfocus" -> {
                activeView?.unfocusInput()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        activeView = null
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val CHANNEL_NAME = "dev.anywhere/terminal_input"
        const val VIEW_TYPE = "dev.anywhere/terminal_input_view"
    }
}

private class NativeTerminalInputPlatformView(
    private val context: Context,
    private val channel: MethodChannel,
) : PlatformView {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val editText = object : EditText(context) {
        override fun onCreateInputConnection(outAttrs: EditorInfo): InputConnection? {
            outAttrs.inputType = InputType.TYPE_CLASS_TEXT or
                InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or
                InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
            outAttrs.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_ACTION_NONE
            val base = super.onCreateInputConnection(outAttrs) ?: return null
            return TerminalInputConnection(base)
        }
    }.apply {
        setBackgroundColor(Color.TRANSPARENT)
        setTextColor(Color.TRANSPARENT)
        isCursorVisible = false
        isFocusable = true
        isFocusableInTouchMode = true
    }

    override fun getView(): View = editText

    fun focusInput() {
        mainHandler.post {
            editText.requestFocus()
            val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
            imm.showSoftInput(editText, InputMethodManager.SHOW_IMPLICIT)
        }
    }

    fun unfocusInput() {
        mainHandler.post {
            editText.clearFocus()
            val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
            imm.hideSoftInputFromWindow(editText.windowToken, 0)
        }
    }

    override fun dispose() {
        unfocusInput()
    }

    private inner class TerminalInputConnection(target: InputConnection) :
        InputConnectionWrapper(target, true) {

        private fun clearBackingEditable() {
            super.finishComposingText()
            if (editText.text?.isNotEmpty() == true) {
                editText.text?.clear()
            }
        }

        override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean {
            val committed = text?.toString().orEmpty()
            clearBackingEditable()
            if (committed.isNotEmpty()) {
                mainHandler.post {
                    channel.invokeMethod("onCommitText", mapOf("text" to committed))
                }
            }
            return true
        }

        override fun setComposingText(text: CharSequence?, newCursorPosition: Int): Boolean {
            val composing = text?.toString().orEmpty()
            mainHandler.post {
                channel.invokeMethod("onComposingText", mapOf("text" to composing))
            }
            return super.setComposingText(text, newCursorPosition)
        }

        override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean {
            clearBackingEditable()
            if (beforeLength > 0) {
                mainHandler.post {
                    channel.invokeMethod("onDeleteBackward", mapOf("count" to beforeLength))
                }
            }
            return true
        }

        override fun deleteSurroundingTextInCodePoints(
            beforeLength: Int,
            afterLength: Int,
        ): Boolean {
            return deleteSurroundingText(beforeLength, afterLength)
        }

        override fun sendKeyEvent(event: KeyEvent): Boolean {
            val isDown = event.action == KeyEvent.ACTION_DOWN
            val keyName = mapAndroidKeyCode(event.keyCode)
            if (keyName != null) {
                val mods = buildModsBits(event)
                mainHandler.post {
                    channel.invokeMethod(
                        "onKeyEvent",
                        mapOf(
                            "key" to keyName,
                            "modsBits" to mods,
                            "isDown" to isDown,
                        ),
                    )
                }
                return true
            }
            return super.sendKeyEvent(event)
        }

        override fun performEditorAction(editorAction: Int): Boolean {
            mainHandler.post {
                channel.invokeMethod(
                    "onKeyEvent",
                    mapOf(
                        "key" to "enter",
                        "modsBits" to 0,
                        "isDown" to true,
                    ),
                )
            }
            return true
        }
    }

    private fun buildModsBits(event: KeyEvent): Int {
        var bits = 0
        if (event.isShiftPressed) bits = bits or (1 shl 0)
        if (event.isCtrlPressed) bits = bits or (1 shl 1)
        if (event.isAltPressed) bits = bits or (1 shl 2)
        if (event.isMetaPressed) bits = bits or (1 shl 3)
        return bits
    }

    private fun mapAndroidKeyCode(code: Int): String? = when (code) {
        KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> "enter"
        KeyEvent.KEYCODE_DEL -> "backspace"
        KeyEvent.KEYCODE_FORWARD_DEL -> "delete"
        KeyEvent.KEYCODE_TAB -> "tab"
        KeyEvent.KEYCODE_ESCAPE -> "escape"
        KeyEvent.KEYCODE_DPAD_UP -> "arrow_up"
        KeyEvent.KEYCODE_DPAD_DOWN -> "arrow_down"
        KeyEvent.KEYCODE_DPAD_LEFT -> "arrow_left"
        KeyEvent.KEYCODE_DPAD_RIGHT -> "arrow_right"
        KeyEvent.KEYCODE_MOVE_HOME -> "home"
        KeyEvent.KEYCODE_MOVE_END -> "end"
        KeyEvent.KEYCODE_PAGE_UP -> "page_up"
        KeyEvent.KEYCODE_PAGE_DOWN -> "page_down"
        else -> null
    }
}
