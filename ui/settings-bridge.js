// Zuno's native Settings bridge uses the pinned Atticus window, navigation and styles.
(() => {
    const $ = id => document.getElementById(id);
    const send = message => window.webkit.messageHandlers.st.postMessage(message);
    const main = document.querySelector('main');
    const keys = {wakeWord:'wake', wakeWordName:'wakeName'};
    let data = {}, page = 'general', lastLanguage;
    const row = (label, control, help = '') => '<div class="row"><div class="t"><b>' + label + '</b><span>' + help + '</span></div>' + control + '</div>';
    const group = (label, rows) => '<h3>' + label + '</h3><div class="group">' + rows + '</div>';
    const button = (id, title) => '<button class="btn" id="' + id + '">' + title + '</button>';
    const field = (id, label, placeholder = '', stored = false) => '<input class="field" id="' + id + '" aria-label="' + label + '" placeholder="' + placeholder + '"' + (stored ? ' data-k="' + id + '"' : '') + '>';
    const check = (key, label, help) => row(label, '<label class="sw"><input type="checkbox" aria-label="' + label + '" data-k="' + key + '"></label>', help);
    const select = (key, label, options = []) => row(label, '<select data-k="' + key + '" aria-label="' + label + '">' + options.map(([k,v]) => '<option value="' + k + '">' + v + '</option>').join('') + '</select>');
    const range = (key, label, min, max, step) => row(label, '<output id="' + key + 'Out"></output><input aria-label="' + label + '" data-k="' + key + '" type="range" min="' + min + '" max="' + max + '" step="' + step + '">');
    const pane = (id, label, desc, content) => '<section id="' + id + '"><h1>' + label + '</h1><p class="lede">' + desc + '</p>' + content + '</section>';
    const list = id => '<div class="group" id="' + id + '"></div>';
    const languages = [['auto','Automatic'],['en','English'],['it','Italiano'],['es','Español'],['fr','Français'],['de','Deutsch']];
    const logoStatus = document.querySelector('.me span');
    $('agentsnav').dataset.s = 'agents';
    main.innerHTML = [
        pane('general','General','Your shortcut. Your way to talk.',
            group('Shortcut',row('Your shortcut',button('change','Change Shortcut') + button('resetHotkey','Use Default'),'<span id="shortcut"></span>') +
                row('Shortcut behavior','<div class="seg" role="group" data-k="talkMode"><button data-v="hold">Hold to talk</button><button data-v="toggle">Press to toggle</button></div>') +
                check('typeImmediately','Type right away','Open the text field when you use the shortcut.') +
                check('pointerRing','Circle preview','Flash a ring around the pointer when voice input starts.') +
                row('My editor', field('editor','My editor','Installed app name',true)) + select('search','Web search service')) +
            group('Scheduled routines',row('Local commands',button('editRoutines','Manage routines'),'Run a saved command at a time you choose while Zuno is open.')) +
            group('Zuno',check('login','Open at login') + check('warmModel','Keep Apple Intelligence ready','Preload the on-device language model when available.') +
                check('menuIcon','Show in menu bar') + select('uiLanguage','Interface language',languages) + check('paused','Pause Zuno') + row('Quit Zuno',button('quit','Quit')))),
        pane('voice','Voice &amp; Sound','How Zuno hears you and talks back.',
            group('Listening',select('microphone','Microphone') + select('locale','On-device speech language') +
                row('Wake word',field('wakeWordName','Wake name','Zuno',true) + '<label class="sw"><input aria-label="Wake word" type="checkbox" data-k="wakeWord"></label>','<span id="wakeStatus" role="status"></span><br><span id="detector"></span>') +
                '<div id="wakeEnginePanel">' + select('wakeEngine','Wake listener',[['continuous','Continuous · Apple Speech'],['keyword','Dedicated · Clover style']]) + '</div>' +
                select('speechModel','Speech model',[['speech','Apple Speech'],['whisper','Whisper · whisper.cpp']])) +
            '<div id="whisperPanel">' + group('Local Whisper',select('whisperModel','Whisper model',[['small','Small · 190 MB'],['turbo','Turbo · 574 MB'],['large','Large v3 · 1.1 GB']]) +
                select('whisperLanguage','Language',languages.concat([['hi','Hindi'],['ja','Japanese'],['zh','Chinese'],['pt','Portuguese']])) +
                row('Model files',button('whisperInstall','Set up whisper.cpp') + button('whisperDownload','Download') + button('whisperCancel','Cancel download') + button('whisperDelete','Remove model'),'<span id="whisperStatus"></span>')) + '</div>' +
            group('Voice and sounds',check('speak','Read answers aloud') + row('Test voice',button('testVoice','Test voice')) + range('voiceRate','Voice speed',120,300,1) +
                check('listeningCue','Listening sound','Play the Pip when Zuno hears its name or the microphone is ready.') +
                row('Listening sound',button('zunoTestCue','Play Pip')) + range('volume','Sound volume',0,0.6,0.01))),
        pane('box','Box &amp; Display','Your answer box. Your screen.',group('Answer box',check('float','Keep the orb above other windows') +
            check('followPointer','Follow my pointer','Open on the display containing the pointer.') + check('autoMinimize','Automatically minimize the box') +
            check('fullFold','More info when minimized')) + group('Screen',row('Share a window or display',button('zunoPickScreen','Choose screen…'),'Drag over the preview to share just a region.') + check('hideWhenSharing','Hide from screen sharing','Applies in compatible capture apps.'))),
        pane('brain','Intelligence','Commands run first. Choose how Zuno handles unfamiliar requests.', group('On this Mac',check('localPlanner','On-device planner','Use Apple Intelligence to interpret unfamiliar wording. Review each plan before it runs. Commands only disables AI.')) + group('Answer provider',select('intelligenceMode','Routing mode') + select('provider','AI provider') +
            '<div id="ollamaPanel">' + row('Local Ollama model',field('model','Local Ollama model','Model ID',true)) + '</div><div id="apiPanel">' +
            select('service','Service') + '<div id="azureOptions">' + row('API version', field('azureVersion','Azure version','v1',true)) + '</div>' +
            row('API base URL',field('apiBase','API base URL','https://provider.example/v1',true)) + row('Model or deployment',field('apiModel','API model','Model ID',true)) +
            row('Available models',button('loadModels','Fetch models') + '<select id="availableModels" aria-label="Available models" hidden></select>') +
            row('API key',button('apiKey','Set or remove key'),'Stored in Keychain for this endpoint.') + row('Input · USD per million',field('inputRate','Input price','Optional',true)) +
            row('Output · USD per million',field('outputRate','Output price','Optional',true)) +
            check('aiActions','Suggest app actions','Requires Maximum capability. Review each action before it runs.') + '</div>')),
        pane('agents','Agents','Name a routine, then say “Run morning apps” or choose a daily time.',
            group('New routine',row('Name',field('routineName','Routine name','Morning apps')) + row('Command',field('routineText','Command','Open Chrome then open Notes')) +
                row('Daily time','<input type="time" id="routineTime" aria-label="Optional daily time">','Leave empty to run on demand.') + row('Save routine',button('saveRoutine','Save'))) + '<h3>Saved routines</h3>' + list('routines')),
        pane('dictation','Dictation','Speak for up to one minute. Finish to copy the transcript to your clipboard.',
            group('Dictate',row('Microphone',button('dictate','Start dictation')) + check('saveDictations','Save dictation history','Keep transcripts on this Mac.')) +
            '<h3>History</h3>' + list('dictations')),
        pane('meetings','Meetings','Keep meeting notes on this Mac. Record a microphone clip of up to one minute or write a note.',
            group('Meeting note',row('Title',field('meetingName','Meeting title','Meeting title')) + row('Notes','<textarea id="note" class="field" aria-label="Meeting notes"></textarea>') +
                row('Save notes',button('saveNote','Save note') + button('meetingClip','Record microphone clip'))) + '<h3>Saved meetings</h3>' + list('meetingEntries')),
        pane('memory','Memory','Teach Zuno how you say app names.',group('Learning',check('learnNames','Learn from corrections','Remember a near-spelling when you correct a failed voice launch with a typed command.')) +
            group('App names',row('Name Zuno hears',field('heardName','Name Zuno hears','Geet hub')) + row('Installed app',field('targetName','Installed app','GitHub Desktop')) +
                row('Add name',button('saveAlias','Add'))) + list('aliases')),
        pane('usage','Usage','The last five completed requests stay in memory for this session.',
            '<div id="usageTotals"></div>' +
            group('AI calls',row('Latest 200 calls',button('clearUsage','Clear usage'),'Costs use provider data or your model rates. A dash means unavailable.')) + list('usageEntries') +
            group('History',row('Requests','<span id="stats"></span>') + row('Search',field('askq','Search asks and answers')) + row('Forget this conversation',button('clearRecent','Forget'))) + list('asklist')),
        pane('account','Account &amp; Access','Review the macOS permissions used by Zuno.',
            group('Permissions',[['mic','Microphone'],['speech','Speech Recognition'],['ax','Accessibility'],['screen','Screen Recording'],['auto','Automation']].map(([k,v]) => row(v,button('privacy-'+k,'Open Settings'),'<span id="perm-'+k+'"></span>')).join('')) +
            group('AI access',row('Answer provider',button('configureProvider','Open Intelligence')))),
        pane('about','About &amp; Updates','<span id="aboutver"></span>',group('Updates',row('Published releases',button('releases','View releases')) +
            row('What’s new',button('whatsNew','Open build notes'))) + group('Zuno',row('Source code',button('github','Open source')))),
        pane('feedback','Report feedback','Review what you want to include before opening a GitHub issue.',group('Feedback',
            row('Your feedback','<textarea id="feedbacktext" class="field" maxlength="4000" aria-label="Your feedback"></textarea>') +
            row('Include my last ask','<input type="checkbox" id="feedbackinclude" aria-label="Include my last ask">') + '<pre id="feedbackbody"></pre>' +
            row('Issue draft',button('feedbackOpen','Copy and open GitHub')))),
        '<section id="find"><h1>Search settings</h1><div class="group" id="results"></div></section>',
        '<p class="note" id="nativeNotice" role="status"></p>'
    ].join('');
    const tab = id => {
        if (!$(id)?.matches('section')) return;
        page = id;
        document.querySelectorAll('section').forEach(s => s.classList.toggle('on', s.id === id));
        document.querySelectorAll('nav [data-s]').forEach(b => {
            b.classList.toggle('on', b.dataset.s === id);
            if (b.dataset.s === id) b.setAttribute('aria-current','page'); else b.removeAttribute('aria-current');
        });
        main.scrollTop = 0;
        if (id !== 'find') $('setq').closest('.me').classList.remove('finding');
    };
    window.st = {tab, feedback(result) {
        if (result.revision === revision) { $('feedbackbody').textContent = result.body; $('feedbackOpen').disabled = !$('feedbacktext').value.trim(); }
    }};
    document.querySelectorAll('nav [data-s]').forEach(b => b.onclick = () => tab(b.dataset.s));
    $('navsel').hidden = true;
    $('findbtn').onclick = () => { $('setq').closest('.me').classList.add('finding'); $('setq').focus(); $('setq').oninput(); };
    $('setq').oninput = () => {
        tab('find'); const query = $('setq').value.toLowerCase();
        $('results').replaceChildren();
        for (const s of document.querySelectorAll('section:not(#find)')) {
            const title = s.querySelector('h1')?.textContent;
            if (!title || !s.textContent.toLowerCase().includes(query)) continue;
            const b = document.createElement('button'); b.className = 'btn'; b.textContent = title; b.onclick = () => tab(s.id); $('results').append(b);
        }
        if (!$('results').childElementCount) $('results').textContent = 'No matching settings.';
    };
    $('setq').onkeydown = e => { if (e.key === 'Escape') tab('general'); };
    window.showModels = names => {
        const select = $('availableModels');
        select.replaceChildren(new Option('Choose…',''), ...names.map(name => new Option(name, name)));
        select.hidden = !names.length;
    };
    $('availableModels').onchange = event => {
        if (event.target.value) send({aion:'set', key:'apiModel', value:event.target.value});
    };
    const action = (id, name = id, extra = () => ({})) => $(id).onclick = () => send({do:name,...extra()});
    for (const id of ['loadModels','clearUsage','resetHotkey','quit','testVoice','apiKey','github','whatsNew','releases','clearRecent','feedbackOpen','whisperInstall']) action(id);
    action('change','record'); action('zunoPickScreen','chooseScreen'); action('zunoTestCue','testListeningCue');
    for (const key of ['mic','speech','ax','screen','auto']) action('privacy-'+key,'privacy',() => ({key}));
    action('saveRoutine','saveRoutine',() => ({title:$('routineName').value, text:$('routineText').value, time:$('routineTime').value}));
    action('saveNote','saveNote',() => ({title:$('meetingName').value, text:$('note').value}));
    action('dictate','recordClip',() => ({list:'dictations'}));
    action('meetingClip','recordClip',() => ({list:'meetings', title:$('meetingName').value}));
    action('saveAlias','saveAlias',() => ({text:$('heardName').value,title:$('targetName').value}));
    for (const id of ['whisperDownload','whisperCancel','whisperDelete']) action(id,id,() => ({id:data.values.whisperModel}));
    $('editRoutines').onclick = () => tab('agents'); $('configureProvider').onclick = () => tab('brain');
    let revision = 0;
    const preview = () => { $('feedbackOpen').disabled = true; send({do:'feedbackPreview',revision:++revision,include:$('feedbackinclude').checked,text:$('feedbacktext').value}); };
    $('feedbacktext').oninput = preview; $('feedbackinclude').onchange = preview; $('feedbackOpen').disabled = true;
    document.addEventListener('change', e => {
        const n = e.target, key = n.dataset.k;
        if (key) send({aion:'set',key:keys[key] || key,value:n.type === 'checkbox' ? n.checked : n.type === 'range' ? n.valueAsNumber : n.value.trim()});
    });
    document.querySelectorAll('.seg [data-v]').forEach(b => b.onclick = () => send({aion:'set',key:b.parentNode.dataset.k,value:b.dataset.v}));
    function item(list, title, text, actions = []) {
        const line = document.createElement('div'); line.className = 'row';
        const label = document.createElement('div'); label.className = 't';
        const b = document.createElement('b'), detail = document.createElement('span');
        b.textContent = title; detail.textContent = text; detail.style.whiteSpace = 'pre-wrap'; label.append(b,detail); line.append(label);
        for (const [title, callback] of actions) {
            const control = document.createElement('button'); control.className = 'btn'; control.textContent = title;
            control.onclick = callback; line.append(control);
        }
        $(list).append(line);
    }
    function usage(rows) {
        const totals = $('usageTotals');
        totals.replaceChildren();
        const money = value => '$' + value.toFixed(5);
        const counted = rows.filter(r => Number.isFinite(r.input) && Number.isFinite(r.output));
        const priced = rows.filter(r => Number.isFinite(r.cost));
        const tokens = counted.reduce((sum, r) => sum + r.input + r.output, 0);
        const cost = priced.reduce((sum, r) => sum + r.cost, 0);
        const metrics = [
            ['API calls', rows.length],
            ['Known tokens', counted.length ? tokens.toLocaleString() : '—'],
            [priced.some(r => r.estimated) ? 'Est. known cost' : 'Known cost', priced.length ? money(cost) : '—']
        ];
        for (const [title, value] of metrics) {
            const card = document.createElement('div');
            const label = document.createElement('span');
            const amount = document.createElement('strong');
            label.textContent = title;
            amount.textContent = value;
            card.append(label, amount);
            totals.append(card);
        }
        $('usageEntries').replaceChildren();
        for (const r of rows) {
            const costText = Number.isFinite(r.cost) ? (r.estimated ? '≈ ' : '') + money(r.cost) : '—';
            item('usageEntries', r.service + ' · ' + r.model,
                [String(r.input ?? '—') + ' in', String(r.output ?? '—') + ' out', costText, r.elapsed + ' ms'].join('  ·  '));
        }
        if (!rows.length) item('usageEntries','No API calls recorded.','');
    }
    function history() {
        $('asklist').replaceChildren();
        const q = $('askq').value.toLowerCase();
        for (const r of data.recent || []) if ((r.ask + r.reply).toLowerCase().includes(q)) item('asklist',r.ask,r.reply);
        if (!$('asklist').childElementCount) item('asklist',q ? 'No matching requests.' : 'No requests yet.','');
    }
    $('askq').oninput = history;
    window.zunoWakeStatus = s => { $('wakeStatus').textContent = s; };
    window.aionSettings = next => {
        const old = data.values || {};
        data = next; const v = data.values || {};
        if (old.service !== v.service || old.apiBase !== v.apiBase) window.showModels([]);
        for (const n of document.querySelectorAll('[data-k]')) {
            const k = keys[n.dataset.k] || n.dataset.k;
            const opts = data.options?.[k];
            if (opts && n.tagName === 'SELECT' && JSON.stringify(opts) !== n.dataset.options) {
                n.replaceChildren(...opts.map(([value,label]) => new Option(label,value))); n.dataset.options = JSON.stringify(opts);
            }
            if (n.type === 'checkbox') n.checked = !!v[k];
            else if (n.classList.contains('seg')) for (const b of n.querySelectorAll('button')) {
                b.classList.toggle('on', b.dataset.v === v[k]); b.setAttribute('aria-pressed', String(b.dataset.v === v[k]));
                b.style.background = b.dataset.v === v[k] ? 'var(--sel)' : '';
            } else if (n !== document.activeElement || n.tagName === 'SELECT') n.value = v[k] ?? '';
        }
        if (lastLanguage !== v.uiLanguage) { lastLanguage = v.uiLanguage; window.i18n?.setLanguage(lastLanguage || 'auto'); }
        if (logoStatus) logoStatus.textContent = v.paused ? 'Paused' : v.intelligenceMode || 'Offline first';
        $('shortcut').textContent = [data.hotkey, data.shortcutHint].filter(Boolean).join(' · ');
        $('change').textContent = data.recording ? 'Cancel recording' : 'Change Shortcut';
        $('resetHotkey').hidden = data.hotkey === '⌃⌥Space';
        $('ver').textContent = 'Zuno ' + data.version; $('aboutver').textContent = $('ver').textContent + ' · ' + data.platform;
        if (data.icon) $('icon').src = data.icon;
        $('nativeNotice').textContent = data.notice || '';
        $('voiceRateOut').textContent = ((v.voiceRate || 175)/175).toFixed(1) + '×'; $('volumeOut').textContent = Math.round((v.volume || 0)/0.6*100) + '%';
        usage(data.usage || []);
        $('azureOptions').hidden = v.service !== 'Azure OpenAI';
        $('apiPanel').hidden = v.provider !== 'OpenAI-compatible API'; $('ollamaPanel').hidden = v.provider !== 'Ollama';
        $('wakeEnginePanel').hidden = v.speechModel === 'whisper';
        $('whisperPanel').hidden = v.speechModel !== 'whisper'; $('detector').textContent = v.wake ? data.detector || '' : '';
        const w = data.whisper || {}, model = w.models?.find(m => m.id === v.whisperModel);
        const downloading = model?.progress != null;
        $('whisperStatus').textContent = w.error || (!w.server ? 'Install whisper.cpp to use Whisper.' : downloading ? 'Downloading · ' + Math.round(model.progress*100) + '%' : model?.have ? 'Ready on this Mac.' : 'Download the selected model.');
        $('whisperInstall').hidden = !!w.server; $('whisperDownload').hidden = model?.have || downloading;
        $('whisperCancel').hidden = !downloading; $('whisperDelete').hidden = !model?.have;
        window.zunoWakeStatus(data.status);
        for (const [k,state] of Object.entries({mic:data.micStatus,speech:data.speechAccess?'Allowed':'Review in macOS',ax:data.accessibility?'Allowed':'Review in macOS',screen:data.screenAccess?'Allowed':'System picker available',auto:'Per target app'})) $('perm-'+k).textContent = state || '';
        for (const list of ['routines','dictations','meetings']) {
            const container = list === 'meetings' ? 'meetingEntries' : list;
            $(container).replaceChildren();
            for (const r of data.records?.[list] || []) {
                const act = (label,name) => [label, () => send({do:name,list,id:r.id})];
                const actions = list === 'routines' ? [act('Run','runRoutine')] : [act('Copy','copyRecord')];
                if (list === 'meetings') actions.push(act('Export…','exportMeeting'));
                actions.push(act('Remove','deleteRecord'));
                item(container,r.title || r.created,[r.time,r.text].filter(Boolean).join(' · '),actions);
            }
            if (!$(container).childElementCount) item(container,'No entries yet.','');
        }
        $('aliases').replaceChildren();
        for (const [name,target] of Object.entries(data.aliases || {})) item('aliases',name,target,[['Remove',() => send({do:'deleteAlias',id:name})]]);
        for (const [id,list,label] of [['dictate','dictations','Start dictation'],['meetingClip','meetings','Record microphone clip']]) {
            $(id).textContent = data.recordingList === list ? 'Finish recording' : label;
            $(id).disabled = !!v.paused || (data.busy && data.recordingList !== list);
        }
        $('stats').textContent = String(data.requests || 0); history();
    };
    window.i18n?.start('page'); tab('general'); send({aion:'ready'});
})();
