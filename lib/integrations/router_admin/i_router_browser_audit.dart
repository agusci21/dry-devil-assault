/// Sesión de navegador real para logins renderizados por JavaScript.
abstract interface class IRouterBrowserAudit {
  /// Indica si `chromedriver` y Chromium están disponibles.
  Future<bool> isAvailable();

  /// Abre una sesión WebDriver; `null` si no pudo arrancar.
  Future<IRouterBrowserSession?> open();
}

/// Sesión WebDriver de un login.
abstract interface class IRouterBrowserSession {
  /// Intenta autenticarse. La contraseña no se conserva ni se expone.
  Future<bool> login({
    required String url,
    required String user,
    required String password,
  });

  /// Cierra el navegador y el driver.
  Future<void> close();
}
