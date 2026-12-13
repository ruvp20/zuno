// The fixed browser script is exercised against synthetic tab and page state.
const { readFileSync } = require('node:fs');
const { strict: assert } = require('node:assert');
const vm = require('node:vm');
const origin = 'https://open.spotify.com';
let state = 'Play', clicked = 0, loggedOut = false, path = '/search/Drake';
const labels = text => ({ textContent: text, getClientRects: () => [1] });
const play = { ...labels(''), getAttribute: () => state, click: () => { clicked++; state = 'Pause'; } };
const title = labels('Track');
const artist = labels('Drake');
// JXA reads a property through a function and writes it by assignment.
let tabURL = origin + '/';
const tab = { id: () => 42, get url() { return () => tabURL; }, set url(value) { tabURL = value; } };
const tabs = () => [tab];
tabs.push = () => assert.fail('reused tab should not create another tab');
const browserWindow = { tabs };
const context = {
    URL,
    Application: () => ({ windows: () => [browserWindow], activate: () => {} }),
    location: { origin, pathname: path, href: origin + path },
    document: {
        querySelectorAll(selector) {
            if (selector.includes('login')) return loggedOut ? [labels('Log in')] : [];
            if (selector.includes('/artist/')) return [{ ...artist, href: '/artist/test' }];
            return [play];
        },
        querySelector(selector) {
            if (selector.includes('/track/')) return title;
            if (selector.includes('playback-position')) return labels('0:05');
            return artist;
        }
    }
};
vm.createContext(context);
vm.runInContext(readFileSync('Resources/chrome-spotify.js', 'utf8'), context);
assert.equal(context.run(['open', origin + '/']), 'opened');
assert.equal(browserWindow.activeTabIndex, 1);
assert.equal(context.inspect({operation:'artist-link', target:'Drake'}), origin + '/artist/test');
assert.equal(context.inspect({operation:'artist-link', target:'Someone else'}), 'loading');
loggedOut = true;
assert.equal(context.inspect({operation:'artist-link', target:'Drake'}), 'login');
loggedOut = false;
context.location.pathname = '/artist/test';
assert.equal(context.inspect({operation:'artist-play', target:'Drake'}), 'clicked');
assert.equal(clicked, 1);
assert.deepEqual(JSON.parse(context.inspect({operation:'status'})),
    { state:'playing', artist:'Drake', title:'Track', progress:'0:05' });
context.location.origin = 'https://other.example';
assert.equal(context.inspect({operation:'artist-play', target:'Drake'}), 'loading');
console.log('Spotify tab reuse, artist selection, login, click and playback-status fixtures passed');

// A compound request should address the search tab without an extra homepage.
context.location.origin = origin;
context.location.pathname = '/search/Karan%20Aujla';
artist.textContent = 'Karan Aujla';
assert.equal(context.run(['navigate', origin + '/search/Karan%20Aujla']), 'opened');
assert.equal(tab.url(), origin + '/search/Karan%20Aujla');
assert.equal(context.inspect({operation:'artist-link', target:'Karan Aujla'}), origin + '/artist/test');
context.location.pathname = '/artist/test';
assert.equal(context.inspect({operation:'artist-play', target:'Karan Aujla'}), 'clicked');
assert.equal(clicked, 1, 'do not pause an already playing artist');
assert.equal(JSON.parse(context.inspect({operation:'status'})).artist,'Karan Aujla');
console.log('Karan Aujla direct search, tab reuse and no double toggle passed');
assert.equal(context.run(['select']), 'opened')
assert.equal(tab.url(), origin + '/search/Karan%20Aujla')
context.Application = () => ({windows: () => []})
assert.equal(context.run(['select']), 'no-tab')
