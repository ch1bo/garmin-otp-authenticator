import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// PIN entry (4-12 digits): a tap-able numpad grid on touch devices, with a
// digit-only TextInput wheel fallback for button-only devices.
module PinPicker {

const MIN_LENGTH = 4;
const MAX_LENGTH = 12;

function isValid(text as String) as Boolean {
  if (text.length() < MIN_LENGTH || text.length() > MAX_LENGTH) {
    return false;
  }
  var chars = text.toCharArray();
  for (var i = 0; i < chars.size(); i++) {
    if (Alphabet.NUMERIC.indexOf(chars[i]) == -1) {
      return false;
    }
  }
  return true;
}

// Runs a full PIN entry session as its own pushed view: prompts for a PIN,
// optionally makes the user re-enter it to confirm, and retries on invalid
// format or mismatch. Pops itself and calls onDone(pin) once a valid PIN is
// collected, or onCancel() if the user backs out.
function start(confirm as Boolean, onDone as Method, onCancel as Method) as Void {
  WatchUi.pushView(new SessionView(confirm, onDone, onCancel), new SessionDelegate(), WatchUi.SLIDE_LEFT);
}

class SessionView extends WatchUi.View {
  var confirm_ as Boolean;
  var onDone_ as Method;
  var onCancel_ as Method;
  var firstPin_ as String or Null;
  var pending_ as String or Null;
  var cancelled_ as Boolean;
  var started_ as Boolean;

  function initialize(confirm as Boolean, onDone as Method, onCancel as Method) {
    View.initialize();
    confirm_ = confirm;
    onDone_ = onDone;
    onCancel_ = onCancel;
    firstPin_ = null;
    pending_ = null;
    cancelled_ = false;
    started_ = false;
  }

  function onUpdate(dc) {
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
    dc.clear();
  }

  // Runs after the prompt view pops (accept or cancel) - the only safe time
  // to react, since the prompt manages its own view-stack pop/push.
  function onShow() {
    if (cancelled_) {
      WatchUi.popView(WatchUi.SLIDE_RIGHT);
      onCancel_.invoke();
    } else if (pending_ != null) {
      var pin = pending_;
      pending_ = null;
      handle(pin);
    } else if (!started_) {
      started_ = true;
      prompt();
    }
  }

  function prompt() as Void {
    var title = firstPin_ == null ? "Enter PIN" : "Confirm PIN";
    pushPrompt(title, method(:onEntered), method(:onEnteredCancel));
  }

  function onEntered(pin as String) as Void {
    pending_ = pin;
  }

  function onEnteredCancel() as Void {
    cancelled_ = true;
  }

  function handle(pin as String) as Void {
    if (!isValid(pin)) {
      Device.warnToast("PIN must be " + MIN_LENGTH + "-" + MAX_LENGTH + " digits");
      prompt();
    } else if (!confirm_) {
      finish(pin);
    } else if (firstPin_ == null) {
      firstPin_ = pin;
      prompt();
    } else if (firstPin_.equals(pin)) {
      finish(pin);
    } else {
      Device.warnToast("PINs did not match");
      firstPin_ = null;
      prompt();
    }
  }

  function finish(pin as String) as Void {
    WatchUi.popView(WatchUi.SLIDE_RIGHT);
    onDone_.invoke(pin);
  }
}

class SessionDelegate extends WatchUi.BehaviorDelegate {
  function initialize() {
    BehaviorDelegate.initialize();
  }
}

function pushPrompt(title as String, onDone as Method, onCancel as Method) as Void {
  if (WatchUi has :TextPicker) {
    // has :TextPicker implies touch support, which the keypad grid needs.
    var view = new KeypadView(title, onDone, onCancel);
    WatchUi.pushView(view, new KeypadDelegate(view), WatchUi.SLIDE_LEFT);
  } else {
    var view = new TextInput.TextInputView(title, Alphabet.NUMERIC, "");
    WatchUi.pushView(view, new LegacyDelegate(view, onDone, onCancel), WatchUi.SLIDE_LEFT);
  }
}

// A tap-able 3x4 digit grid (1-9, backspace, 0, confirm). There's no
// grid-layout container in the SDK, so positions are computed by hand.
// WatchUi.Button/Selectable turned out to need a hold-then-tap gesture on
// touch devices instead of a plain tap (confirmed on a real Venu 3), so
// this dispatches taps itself via onTap(ClickEvent) + coordinate hit
// testing, same as MainView.mc already does elsewhere in this app.
const KEYPAD_ROWS = 4;
const KEYPAD_COLS = 3;
// Each entry is the action for that grid cell: a digit Number, or :backspace/:confirm.
const KEYPAD_ACTIONS = [1, 2, 3, 4, 5, 6, 7, 8, 9, :backspace, 0, :confirm];

class KeypadView extends WatchUi.View {
  var title_ as String;
  var value_ as String;
  var onDone_ as Method;
  var onCancel_ as Method;
  var gridLeft_ as Number;
  var gridTop_ as Number;
  var cellWidth_ as Number;
  var cellHeight_ as Number;

  function initialize(title as String, onDone as Method, onCancel as Method) {
    View.initialize();
    title_ = title;
    value_ = "";
    onDone_ = onDone;
    onCancel_ = onCancel;
    gridLeft_ = 0;
    gridTop_ = 0;
    cellWidth_ = 0;
    cellHeight_ = 0;
  }

  function onLayout(dc) {
    var w = dc.getWidth();
    var h = dc.getHeight();
    var top = (h * 0.22).toNumber();
    var rawCellHeight = (h - top) / KEYPAD_ROWS;
    // On round screens, corner buttons get clipped by the bezel unless the
    // whole grid is inset - roughly half a button's height on every side.
    var round = System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_ROUND;
    var pad = round ? (rawCellHeight / 2) : 0;
    gridLeft_ = pad;
    gridTop_ = top + pad;
    cellWidth_ = (w - 2 * pad) / KEYPAD_COLS;
    cellHeight_ = (h - pad - gridTop_) / KEYPAD_ROWS;
  }

  // Maps tap coordinates to a grid action, or null if outside the grid.
  function actionAt(x as Number, y as Number) as Object or Null {
    if (y < gridTop_) {
      return null;
    }
    var col = (x - gridLeft_) / cellWidth_;
    var row = (y - gridTop_) / cellHeight_;
    if (col < 0 || col >= KEYPAD_COLS || row < 0 || row >= KEYPAD_ROWS) {
      return null;
    }
    return KEYPAD_ACTIONS[row * KEYPAD_COLS + col];
  }

  function onUpdate(dc) {
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
    dc.clear();
    drawGrid(dc);
    drawHeader(dc);
  }

  function drawGrid(dc) as Void {
    var gridRight = gridLeft_ + KEYPAD_COLS * cellWidth_;
    var gridBottom = gridTop_ + KEYPAD_ROWS * cellHeight_;
    dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
    for (var r = 1; r < KEYPAD_ROWS; r++) {
      var y = gridTop_ + r * cellHeight_;
      dc.drawLine(gridLeft_, y, gridRight, y);
    }
    for (var c = 1; c < KEYPAD_COLS; c++) {
      var x = gridLeft_ + c * cellWidth_;
      dc.drawLine(x, gridTop_, x, gridBottom);
    }
    for (var i = 0; i < KEYPAD_ACTIONS.size(); i++) {
      var col = i % KEYPAD_COLS;
      var row = i / KEYPAD_COLS;
      var cx = gridLeft_ + col * cellWidth_ + cellWidth_ / 2;
      var cy = gridTop_ + row * cellHeight_ + cellHeight_ / 2;
      var action = KEYPAD_ACTIONS[i];
      if (action == :backspace) {
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, Graphics.FONT_MEDIUM, "X", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
      } else if (action == :confirm) {
        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, Graphics.FONT_MEDIUM, TextInput.CHECKMARK.toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
      } else {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, Graphics.FONT_MEDIUM, action.toString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
      }
    }
  }

  function drawHeader(dc) as Void {
    var masked = "";
    for (var i = 0; i < value_.length(); i++) {
      masked += "*";
    }
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
    dc.drawText(dc.getWidth() / 2, gridTop_ * 0.35, Graphics.FONT_TINY, title_, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    dc.drawText(dc.getWidth() / 2, gridTop_ * 0.75, Graphics.FONT_MEDIUM, masked, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
  }

  function appendDigit(d as Number) as Void {
    if (value_.length() < MAX_LENGTH) {
      value_ += d.toString();
      WatchUi.requestUpdate();
    }
  }

  function backspace() as Void {
    if (value_.length() > 0) {
      value_ = value_.substring(0, value_.length() - 1);
      WatchUi.requestUpdate();
    }
  }

  function confirm() as Void {
    WatchUi.popView(WatchUi.SLIDE_RIGHT);
    onDone_.invoke(value_);
  }

  function cancel() as Void {
    WatchUi.popView(WatchUi.SLIDE_RIGHT);
    onCancel_.invoke();
  }
}

class KeypadDelegate extends WatchUi.BehaviorDelegate {
  var view_ as KeypadView;

  function initialize(view as KeypadView) {
    BehaviorDelegate.initialize();
    view_ = view;
  }

  function onTap(event as WatchUi.ClickEvent) as Boolean {
    var coords = event.getCoordinates();
    var action = view_.actionAt(coords[0], coords[1]);
    if (action == :backspace) {
      view_.backspace();
    } else if (action == :confirm) {
      view_.confirm();
    } else if (action instanceof Number) {
      view_.appendDigit(action);
    }
    return true;
  }

  function onBack() as Boolean {
    view_.cancel();
    return true;
  }
}

class LegacyDelegate extends TextInput.TextInputDelegate {
  var onDone_ as Method;
  var onCancel_ as Method;

  function initialize(view, onDone as Method, onCancel as Method) {
    TextInput.TextInputDelegate.initialize(view);
    onDone_ = onDone;
    onCancel_ = onCancel;
  }

  // TextInputDelegate.onSelect() pops unconditionally after this returns.
  function onTextEntered(text) {
    onDone_.invoke(text);
  }

  // Unlike onSelect(), nothing else pops on cancel/back.
  function onCancel() {
    WatchUi.popView(WatchUi.SLIDE_RIGHT);
    onCancel_.invoke();
  }
}

}
