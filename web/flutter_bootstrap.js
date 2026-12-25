{{flutter_js}}
{{flutter_build_config}}

// Offline support; the strategy is described in offline_worker.js. Relative
// URLs resolve against <base href>, so this works under any deployment path.
const offlineWorker =
  'serviceWorker' in navigator
    ? navigator.serviceWorker
        .register('offline_worker.js', { scope: './', updateViaCache: 'none' })
        .catch(() => null)
    : Promise.resolve(null);

// Hands the worker every file the page loads, including those fetched before
// the worker took control, so the first online visit is enough offline.
function cacheLoadedFiles() {
  offlineWorker.then((registration) => {
    if (!registration || !('PerformanceObserver' in window)) return;
    const send = (cacheUrls) =>
      navigator.serviceWorker.ready.then((ready) => ready.active.postMessage({ cacheUrls }));
    send([window.location.href]);
    new PerformanceObserver((list) => send(list.getEntries().map((entry) => entry.name)))
      .observe({ type: 'resource', buffered: true });
  });
}

// Startup messages and their translations live in index.html.
_flutter.loader.load({
  onEntrypointLoaded: async (engineInitializer) => {
    try {
      const runner = await engineInitializer.initializeEngine();
      await runner.runApp();
      window.matriksStartup.finish();
      cacheLoadedFiles();
    } catch (_) {
      window.matriksStartup.fail();
    }
  },
}).catch(() => window.matriksStartup.fail());
