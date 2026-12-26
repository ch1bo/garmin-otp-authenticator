import Toybox.Lang;
import Toybox.WatchUi;

class MainMenu extends WatchUi.Menu2 {
  function initialize() {
    Menu2.initialize({ :title => "Configure" });
    addItem(new MenuItem("New provider", null, :new_provider, null));
    // Devices without a usable action menu need edit/delete entries here
    if (!hasActionMenu() && _providers.size() > 0) {
      addItem(new MenuItem("Edit provider", null, :edit_provider, null));
      addItem(new MenuItem("Delete provider", null, :delete_provider, null));
    }
    addItem(new MenuItem("Delete all", null, :delete_all, null));
    addItem(new MenuItem("Export to settings", null, :export_providers, null));
    addItem(new MenuItem("Import from settings", null, :import_providers, null));
    // TODO: configure pin here
  }
}

class MainMenuDelegate extends WatchUi.Menu2InputDelegate {
  function initialize() {
    WatchUi.Menu2InputDelegate.initialize();
  }

  function onSelect(item) {
    switch (item.getId()) {
    case :new_provider:
      var menu = new ProviderMenu("New provider", null);
      WatchUi.pushView(menu, new ProviderMenuDelegate(menu, null), WatchUi.SLIDE_LEFT);
      return;
    case :edit_provider:
      var editMenu = new WatchUi.Menu2({ :title => "Edit" });
      for (var i = 0; i < _providers.size(); i++) {
        editMenu.addItem(new WatchUi.MenuItem(_providers[i].name_, null, i, null));
      }
      WatchUi.pushView(editMenu, new EditMenuDelegate(), WatchUi.SLIDE_LEFT);
      return;
    case :delete_provider:
      var deleteMenu = new WatchUi.Menu2({ :title => "Delete" });
      for (var i = 0; i < _providers.size(); i++) {
        deleteMenu.addItem(new WatchUi.MenuItem(_providers[i].name_, null, _providers[i], null));
      }
      WatchUi.pushView(deleteMenu, new DeleteMenuDelegate(), WatchUi.SLIDE_LEFT);
      return;
    case :delete_all:
      WatchUi.pushView(new WatchUi.Confirmation("Really delete?"),
                       new DeleteAllConfirmationDelegate(), WatchUi.SLIDE_LEFT);
      return;
    case :export_providers:
      var count = exportToSettings();
      if (!Device.showToast("Exported " + count + " entries")) {
        item.setSubLabel("Exported " + count + " entries");
      }
      return;
    case :import_providers:
      if (canImportFromSettings()) {
        askImportConfirmation();
      } else {
        if (!Device.showToast("Nothing to import")) {
          item.setSubLabel("Nothing to import");
        }
      }
      return;
    }
  }

  function onBack() {
    WatchUi.switchToView(new ProviderList(), new ProviderListDelegate(), WatchUi.SLIDE_RIGHT);
  }
}

class EditMenuDelegate extends WatchUi.Menu2InputDelegate {
  function initialize() {
    WatchUi.Menu2InputDelegate.initialize();
  }

  function onSelect(item) {
    var index = item.getId() as Number;
    logf(DEBUG, "EditMenuDelegate onSelect $1$", [index]);
    var menu = new ProviderMenu("Edit provider", index);
    // Replace the selection list, so "Done" returns to the configure menu
    WatchUi.switchToView(menu, new ProviderMenuDelegate(menu, index), WatchUi.SLIDE_LEFT);
  }
}

class DeleteMenuDelegate extends WatchUi.Menu2InputDelegate {
  function initialize() {
    WatchUi.Menu2InputDelegate.initialize();
  }

  function onSelect(item) {
    log(DEBUG, "DeleteMenuDelegate onSelect");
    var provider = item.getId() as Provider;
    logf(DEBUG, "Deleting $1$", [provider.name_]);
    // Replace the selection list, so it does not show deleted entries afterwards
    WatchUi.switchToView(new WatchUi.Confirmation("Delete " + provider.name_ + "?"),
                         new DeleteConfirmationDelegate(provider),
                         WatchUi.SLIDE_LEFT);
  }
}

class DeleteAllConfirmationDelegate extends WatchUi.ConfirmationDelegate {
  function initialize() {
    WatchUi.ConfirmationDelegate.initialize();
  }

  function onResponse(response) {
    switch (response) {
      case WatchUi.CONFIRM_YES:
        _providers = [];
        _currentIndex = 0;
        saveProviders();
        break;
      case WatchUi.CONFIRM_NO:
        break;
    }
    return true;
  }
}
