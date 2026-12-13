  // Loaded inside the pinned Atticus overlay module.
  let aionState = 'idle', aionHasTurn = false;
  $('ask').placeholder = 'Ask Zuno…';
  $('ask').setAttribute('aria-label', 'Ask Zuno');
  $('point').removeAttribute('aria-pressed');
  $('point').title = 'Share a window or display with Zuno';
  $('point').setAttribute('aria-label', $('point').title);
  $('x').addEventListener('click', () => post({close:true}));
  $('orb').addEventListener('click', () => foldedOrFolding() ? manualFold(false) : post({mic:1}));
  $('orb').setAttribute('role', 'button');
  $('orb').setAttribute('aria-label', 'Voice input');
  $('orb').tabIndex = 0;
  $('orb').addEventListener('keydown', e => {
    if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); $('orb').click(); }
  });
  $('ask').addEventListener('input', () => post({draft: !!$('ask').value}));
  window.aion = {
    history(rows) {
      if ($('thread').childElementCount) return;
      for (const row of rows) {
        const turn = document.createElement('div');
        turn.className = 'turn';
        for (const [kind, text] of [['q',row.ask],['a',row.reply]]) {
          const element = document.createElement('div');
          element.className = kind;
          element.textContent = text;
          turn.appendChild(element);
        }
        $('thread').appendChild(turn);
      }
      fit(false);
      $('thread').scrollTop = $('thread').scrollHeight;
    },
    show(state, route, question, answer) {
      if (state === 'listening') {
        if (aionState !== 'listening') { ui.listen(); aionHasTurn = true; }
        ui.words(question);
      } else if (state === 'running') {
        if (!aionHasTurn) { ui.listen(true); aionHasTurn = true; }
        ui.words(question);
        if (aionState !== 'running') ui.think();
        if (answer) { const a = part('a'); if (a) a.textContent = answer; }
      } else if (state === 'idle') {
        if (answer || question) {
          if (!aionHasTurn) ui.listen(true);
          ui.words(question || route);
          ui.msg(answer || route);
        } else if (aionHasTurn) {
          ui.stopped(route);
          if (route === 'Canceled') turn()?.remove();
        }
        aionHasTurn = false;
      }
      document.body.dataset.zuno = state;
      aionState = state;
      ui.notice(route);
      if (state === 'idle') ui.compose(document.hasFocus());
      fit();
    },
    wake(status) { if (aionState === 'idle') ui.notice(status); },
    clearHistory() { ui.reset(); fit(); },
    visible(on) { ui.visible(on); },
    fold(on) { if (foldedOrFolding() !== on) manualFold(on); },
    foldSettled(id) { ui.foldSettled(id); },
    compose() { if (aionState === 'idle') ui.compose(true); },
    settings(auto, full) { ui.autoMinimize(auto); ui.tiny(!full); }
  };
  $('card').addEventListener('pointerenter', () => { if (aionState === 'idle') ui.hover(true); });
