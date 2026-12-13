// AION's fixed Chrome adapter. Request text is data; only these DOM operations run.
function run(args) {
    const chrome = Application('com.google.Chrome');
    const operation = args[0], target = args[1] || '';
    const spotify = 'https://open.spotify.com/';
    let window, tab;
    for (const w of chrome.windows()) {
        const candidate = w.tabs().find(t => String(t.url() || '').indexOf(spotify) === 0);
        if (candidate) { window = w; tab = candidate; break; }
    }
    if (operation === 'select' && !tab) return 'no-tab';
    if (operation === 'open' || operation === 'navigate' || operation === 'select') {
        if (!tab) {
            window = chrome.windows()[0];
            if (!window) { chrome.windows.push(chrome.Window()); window = chrome.windows()[0]; }
            window.tabs.push(chrome.Tab({url: target || spotify}));
            tab = window.tabs()[window.tabs().length - 1];
        } else if (operation === 'navigate') {
            tab.url = target;
        }
        window.activeTabIndex = window.tabs().findIndex(t => t.id() === tab.id()) + 1;
        window.index = 1;
        chrome.activate();
        return 'opened';
    }
    if (!tab) return 'no-tab';
    const payload = JSON.stringify({operation, target});
    return tab.execute({javascript: '(' + inspect.toString() + ')(' + payload + ')'});
}

function inspect(input) {
    if (location.origin !== 'https://open.spotify.com') return 'loading';
    const visible = node => node && node.getClientRects().length && !node.disabled;
    const find = selector => Array.from(document.querySelectorAll(selector)).find(visible);
    const playPause = () => find('[data-testid="control-button-playpause"]');
    const buttonLabel = button => button?.getAttribute('aria-label') || '';
    const artist = () => document.querySelector('[data-testid="now-playing-widget"] [href*="/artist/"]')?.textContent.trim() || '';
    const title = () => document.querySelector('[data-testid="now-playing-widget"] [href*="/track/"]')?.textContent.trim() || '';
    const state = () => /^Pause\b/i.test(buttonLabel(playPause())) ? 'playing' :
        /^Play\b/i.test(buttonLabel(playPause())) ? 'paused' : 'loading';
    const same = (a,b) => a.localeCompare(b, undefined, {sensitivity:'base'}) === 0;
    if (input.operation === 'status') {
        const current = state();
        const progress = document.querySelector('[data-testid="playback-position"]')?.textContent.trim() || '';
        return JSON.stringify({state: current, artist: artist(), title: title(), progress});
    }
    if (find('a[href*="accounts.spotify.com"][data-testid*="login"], [data-testid="login-button"]')) return 'login';
    if (input.operation === 'artist-link') {
        if (!location.pathname.startsWith('/search/')) return 'loading';
        const match = Array.from(document.querySelectorAll('a[href*="/artist/"]')).find(link =>
            visible(link) && same(link.textContent.trim(), input.target));
        if (!match) return 'loading';
        const url = new URL(match.href, location.href);
        return url.origin === location.origin && /^\/artist\/[a-z0-9]+$/i.test(url.pathname) ? url.href : 'loading';
    }
    if (input.operation === 'artist-play') {
        if (!location.pathname.startsWith('/artist/')) return 'loading';
        const header = document.querySelector('main h1');
        if (!header || !same(header.textContent.trim(), input.target)) return 'loading';
        const button = find('main [data-testid="play-button"]');
        if (!button) return 'loading';
        if (!/^Pause\b/i.test(buttonLabel(button))) button.click();
        return 'clicked';
    }
    if (input.operation === 'next') {
        const button = find('[data-testid="control-button-skip-forward"]');
        if (!button) return 'loading';
        button.click();
        return 'clicked';
    }
    const button = playPause(), current = state();
    if (!button || current === 'loading') return 'loading';
    if ((input.operation === 'pause' && current === 'playing') ||
        (input.operation === 'resume' && current === 'paused')) button.click();
    return 'clicked';
}
