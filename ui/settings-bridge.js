(() => {
    const settings = window.webkit.messageHandlers.st;
    const send = (action, key, value) => settings.postMessage({aion:action, key, value});
    const supported = {
        wakeWord: 'wake', autoMinimize: 'autoMinimize', fullFold: 'fullFold',
        aionLocale: 'locale', aionProvider: 'provider', aionModel: 'model',
        aionEditor: 'editor', aionSearch: 'search', aionFloat: 'float'
    };
    const nativeActions = new Set(['github','quit']);
    const keyOf = node => node.closest('[data-k]')?.dataset.k;
    const ready = () => {
        document.querySelectorAll('main button, main input, main select, main textarea, main a[data-do], #agentsnav, #change').forEach(node => {
            if (supported[keyOf(node)] || nativeActions.has(node.dataset.do)) return;
            if (node.tagName === 'BUTTON' && node.closest('#apps') && node.id === 'appsback') return;
            node.disabled = true;
            node.setAttribute('aria-disabled', 'true');
            node.title = 'Unavailable in this AION build';
        });
        document.querySelectorAll('main a[data-do][aria-disabled]').forEach(node => {
            node.addEventListener('click', e => { e.stopImmediatePropagation(); e.preventDefault(); }, true);
        });
        document.querySelector('#brainlede').textContent = 'Choose how AION answers. Supported commands run locally.';
        const wake = document.querySelector('[data-k=wakeWordName]');
        if (wake) { wake.value = 'AION'; wake.readOnly = true; wake.disabled = false; }
        const row = wake?.closest('.row');
        const toggle = row?.querySelector('input[type=checkbox]');
        if (toggle) { toggle.dataset.k = 'wakeWord'; toggle.disabled = false; }
        for (const [pane, markup] of [
            ['voice', '<div class="row"><div class="t"><b>On-device speech language</b></div><select aria-label="Speech language" data-k="aionLocale"></select></div>'],
            ['box', '<div class="row"><div class="t"><b>Keep the box above other windows</b></div><label class="sw"><input type="checkbox" aria-label="Keep box above other windows" data-k="aionFloat"></label></div>'],
            ['brain', '<div class="row"><div class="t"><b>Answer provider</b></div><select aria-label="Answer provider" data-k="aionProvider"></select></div><div class="row" id="aionModelRow"><div class="t"><b>Local Ollama model</b></div><input class="field" aria-label="Local Ollama model" data-k="aionModel"></div>'],
            ['general', '<div class="row"><div class="t"><b>My editor</b></div><input class="field" aria-label="My editor" placeholder="Installed app name" data-k="aionEditor"></div><div class="row"><div class="t"><b>Web search service</b></div><select aria-label="Web search service" data-k="aionSearch"></select></div>']
        ]) document.querySelector('#' + pane + ' .group')?.insertAdjacentHTML('afterbegin', markup);
        document.querySelector('#ver').textContent = 'AION 0.3.0';
        document.querySelector('#aboutver').textContent = 'AION 0.3.0 · Atticus UI';
        document.addEventListener('change', event => {
            const node = event.target, key = supported[node.dataset.k];
            if (key) send('set', key, node.type === 'checkbox' ? node.checked : node.value);
        }, true);
        send('ready', '', '');
    };
    window.aionSettings = function (data) {
        for (const key of Object.keys(supported)) {
            const node = document.querySelector('[data-k="' + key + '"]');
            if (!node) continue;
            const name = supported[key], options = data.options[name];
            if (options) node.replaceChildren(...options.map(([value,label]) => new Option(label,value)));
            if (node.type === 'checkbox') node.checked = !!data.values[name];
            else node.value = data.values[name] || '';
        }
        if (data.platform) document.querySelector('#aboutver').textContent = 'AION 0.3.0 · ' + data.platform;
        if (data.icon) for (const id of ['icon','bigicon']) document.getElementById(id).src = data.icon;
    };
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', ready, {once:true});
    else ready();
})();
