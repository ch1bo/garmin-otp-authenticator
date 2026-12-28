using Toybox.Application;
using Toybox.Test;

(:test)
function pin_default_disabled_test(logger) {
  return !isPinEnabled();
}

(:test)
function pin_set_and_verify_test(logger) {
  Application.Storage.deleteValue("pin");
  assertEqual("no pin set", false, hasPinSet());
  setPin("13579");
  assertEqual("pin set", true, hasPinSet());
  assertEqual("correct pin", true, verifyPin("13579"));
  assertEqual("wrong pin", false, verifyPin("00000"));
  Application.Storage.deleteValue("pin");
  return true;
}

(:test)
function pin_lockout_test(logger) {
  resetPinAttempts();
  assertEqual("not locked out initially", false, isPinLockedOut());
  for (var i = 0; i < MAX_PIN_ATTEMPTS - 1; i++) {
    incrementPinAttempts();
  }
  assertEqual("not locked out below threshold", false, isPinLockedOut());
  incrementPinAttempts();
  assertEqual("locked out at threshold", true, isPinLockedOut());
  resetPinAttempts();
  assertEqual("reset clears lockout", false, isPinLockedOut());
  return true;
}

(:test)
function pin_set_resets_lockout_test(logger) {
  resetPinAttempts();
  for (var i = 0; i < MAX_PIN_ATTEMPTS; i++) {
    incrementPinAttempts();
  }
  assertEqual("locked out before set", true, isPinLockedOut());
  setPin("2468");
  assertEqual("setPin clears lockout", false, isPinLockedOut());
  Application.Storage.deleteValue("pin");
  return true;
}
