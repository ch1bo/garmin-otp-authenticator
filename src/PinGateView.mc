import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Backdrop the PIN entry session is pushed on top of.
class PinGateView extends WatchUi.View {
  var started_ as Boolean;

  function initialize() {
    View.initialize();
    started_ = false;
  }

  function onShow() {
    if (!started_) {
      started_ = true;
      PinPicker.start(false, method(:onEntered), method(:onCancelled));
    }
  }

  function onUpdate(dc) {
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
    dc.clear();
  }

  function onEntered(pin as String) as Void {
    if (verifyPin(pin)) {
      resetPinAttempts();
      WatchUi.switchToView(new MainView(), new MainViewDelegate(), WatchUi.SLIDE_IMMEDIATE);
      return;
    }
    var attempts = incrementPinAttempts();
    logf(WARN, "Incorrect PIN attempt $1$", [attempts]);
    if (attempts >= MAX_PIN_ATTEMPTS) {
      WatchUi.switchToView(new PinLockedOutView(), new PinLockedOutDelegate(), WatchUi.SLIDE_IMMEDIATE);
    } else {
      Device.warnToast("Incorrect PIN");
      PinPicker.start(false, method(:onEntered), method(:onCancelled));
    }
  }

  function onCancelled() as Void {
    System.exit();
  }
}

class PinGateDelegate extends WatchUi.BehaviorDelegate {
  function initialize() {
    BehaviorDelegate.initialize();
  }
}
