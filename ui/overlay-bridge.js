  // Loaded inside the pinned Atticus overlay module.
  let aionState = 'idle', aionHasTurn = false;
  $('ask').placeholder = 'Ask AION…';
  $('ask').setAttribute('aria-label', 'Ask AION');
  $('point').disabled = true;
  $('point').title = 'Screen pointing is unavailable in this build';
  $('x').addEventListener('click', () => post({close:true}));
  $('orb').addEventListener('click', () => foldedOrFolding() ? manualFold(false) : post({mic:1}));
  $('orb').setAttribute('role', 'button');
  $('orb').setAttribute('aria-label', 'Voice input');
  $('orb').tabIndex = 0;
  $('orb').addEventListener('keydown', e => {
    if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); $('orb').click(); }
  });
  window.aion = {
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
        } else if (aionHasTurn) ui.stopped(route);
        aionHasTurn = false;
      }
      aionState = state;
      ui.notice(route);
      if (state === 'idle') ui.compose(document.hasFocus());
      fit();
    },
    wake(on) { if (on && aionState === 'idle') ui.notice('Listening for “Hey AION”'); },
    visible(on) { ui.visible(on); },
    fold(on) { if (foldedOrFolding() !== on) manualFold(on); },
    foldSettled(id) { ui.foldSettled(id); },
    compose() { if (aionState === 'idle') ui.compose(true); },
    settings(auto, full) { ui.autoMinimize(auto); ui.tiny(!full); }
  };
  $('card').addEventListener('pointerenter', () => { if (aionState === 'idle') ui.hover(true); });
