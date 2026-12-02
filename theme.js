// Shared theme toggle: system default, overridable to light/dark, persisted.
// Pages can hook theme switches with window.__onThemeChange (the map page
// uses it to swap tile layers).
(function () {
    const setIcons = dark => {
        const moon = document.getElementById('iconMoon'), sun = document.getElementById('iconSun');
        if (!moon || !sun) return;
        moon.style.display = dark ? 'block' : 'none';
        sun.style.display = dark ? 'none' : 'block';
    };
    const isDark = t => t === 'dark' || (t === 'system' && matchMedia('(prefers-color-scheme: dark)').matches);
    const apply = t => {
        document.documentElement.setAttribute('data-theme', t === 'system' ? '' : t);
        setIcons(isDark(t));
        localStorage.setItem('map-theme', t);
    };
    const stored = localStorage.getItem('map-theme');
    apply(stored === 'light' || stored === 'dark' ? stored : 'system');

    const boot = () => {
        setIcons(isDark(localStorage.getItem('map-theme') || 'system'));
        const btn = document.getElementById('themeToggle');
        if (btn) btn.addEventListener('click', () => {
            const cur = document.documentElement.getAttribute('data-theme') === 'dark' ? 'dark'
                : (localStorage.getItem('map-theme') === 'light' ? 'light' : 'system');
            apply(cur === 'system' ? 'light' : cur === 'light' ? 'dark' : 'system');
            window.__onThemeChange && window.__onThemeChange();
        });
    };
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
    else boot();

    matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => {
        if ((localStorage.getItem('map-theme') || 'system') === 'system') {
            setIcons(isDark('system'));
            window.__onThemeChange && window.__onThemeChange();
        }
    });
})();
