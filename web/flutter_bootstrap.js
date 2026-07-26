{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  // Preview deploys: never register a caching service worker (stale main.dart.js
  // was leaving a blank canvas after "Continue with demo packs").
  serviceWorkerSettings: null,
});
