// Google Analytics 4 via gtag.js. The measurement id is public configuration.
// Only coarse, non-personal parameters are sent (no names, e-mails or titles).

export function initAnalytics(measurementId) {
  if (!measurementId || !/^G-[A-Z0-9]+$/.test(measurementId)) {
    console.warn('GA4 disabled: no valid measurement id configured');
    return;
  }
  window.dataLayer = window.dataLayer || [];
  window.gtag = function gtag() {
    window.dataLayer.push(arguments);
  };
  window.gtag('js', new Date());
  window.gtag('config', measurementId);

  const script = document.createElement('script');
  script.async = true;
  script.src = `https://www.googletagmanager.com/gtag/js?id=${encodeURIComponent(measurementId)}`;
  document.head.append(script);
}

export function trackEvent(name, params) {
  if (typeof window.gtag === 'function') {
    window.gtag('event', name, params);
  }
}
