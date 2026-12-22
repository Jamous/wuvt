
// ==UserScript==
// @name         Navidrome Playlist Mover
// @namespace    http://tampermonkey.net/
// @version      1.2
// @description  Select and move tracks in Navidrome playlists
// @match        https://music.mylilserver.net/app/*
// @run-at       document-idle
// @grant        none
// ==/UserScript==

(function () {
    'use strict';

    const API = `${location.origin}/jellyfin`;
    const CLIENT = 'Client="PlaylistMover", Device="Browser", DeviceId="playlist-mover", Version="1.0"';

    const TOKEN_KEY = 'ndpm_token';
    const PLAYLIST_KEY = 'ndpm_playlist';
    const POSITION_KEY = 'ndpm_panel_position';

    let token = sessionStorage.getItem(TOKEN_KEY);
    let playlists = [];
    let selectedPlaylist = null;
    let playlistItems = [];
    let selectedIndex = null;
    let activeHash = '';

    const normalize = value =>
        String(value || '').trim().toLowerCase().replace(/\s+/g, ' ');

    const isPlaylistPage = () =>
        /^#\/playlist\/[^/]+/.test(location.hash);

    async function request(path, options = {}) {
        const headers = {
            'Authorization': `MediaBrowser ${CLIENT}, Token="${token}"`,
            ...(options.headers || {})
        };

        const response = await fetch(`${API}${path}`, {
            ...options,
            headers
        });

        if (!response.ok) {
            const message = await response.text();
            throw new Error(`HTTP ${response.status}: ${message}`);
        }

        if (response.status === 204) return null;

        return response.json();
    }

    async function authenticate(username, password) {
        const response = await fetch(`${API}/Users/AuthenticateByName`, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Authorization': `MediaBrowser ${CLIENT}`
            },
            body: JSON.stringify({
                Username: username,
                Pw: password
            })
        });

        if (!response.ok) {
            throw new Error(`Authentication failed: HTTP ${response.status}`);
        }

        const data = await response.json();

        if (!data.AccessToken) {
            throw new Error('The server did not return an access token.');
        }

        token = data.AccessToken;
        sessionStorage.setItem(TOKEN_KEY, token);
    }

    function setStatus(message, error = false) {
        const status = document.getElementById('ndpm-status');
        if (!status) return;

        status.textContent = message;
        status.style.color = error ? '#ff7777' : 'inherit';
    }

    function getPlaylistTable() {
        return [...document.querySelectorAll('table')]
            .map(table => ({
                table,
                rows: [...table.querySelectorAll('tbody tr')]
            }))
            .filter(item => item.rows.length)
            .sort((a, b) => b.rows.length - a.rows.length)[0];
    }

    function getPageNames() {
        return [
            document.title,
            ...[...document.querySelectorAll('h1, h2')]
                .map(element => element.innerText)
        ].map(normalize).filter(Boolean);
    }

    function findMatchingPlaylist() {
        const pageNames = getPageNames();

        return playlists.find(playlist =>
            pageNames.includes(normalize(playlist.Name))
        ) || null;
    }

    async function getPlaylistItems() {
        if (!selectedPlaylist) return [];

        const data = await request(
            `/Playlists/${encodeURIComponent(selectedPlaylist.Id)}/Items?StartIndex=0&Limit=10000`
        );

        if (!Array.isArray(data.Items)) {
            throw new Error('Unexpected playlist response from Navidrome.');
        }

        return data.Items;
    }

    function updateHighlight() {
        document.querySelectorAll('.ndpm-selected')
            .forEach(row => row.classList.remove('ndpm-selected'));

        if (selectedIndex === null) return;

        const result = getPlaylistTable();
        if (!result) return;

        result.rows[selectedIndex]?.classList.add('ndpm-selected');
    }

    function updateSelectionDisplay() {
        const selected = document.getElementById('ndpm-selected');
        const position = document.getElementById('ndpm-position');
        const moveButton = document.getElementById('ndpm-move');

        if (!selected || !position || !moveButton) return;

        if (selectedIndex === null || !playlistItems[selectedIndex]) {
            selected.textContent = 'No track selected';
            moveButton.disabled = true;
            return;
        }

        const item = playlistItems[selectedIndex];

        selected.textContent =
            `${selectedIndex + 1}. ${item.Name} — ${(item.Artists || []).join(', ')}`;

        position.max = playlistItems.length;
        moveButton.disabled = false;
    }

    async function loadPlaylist() {
        selectedIndex = null;
        playlistItems = [];

        updateHighlight();
        updateSelectionDisplay();

        if (!selectedPlaylist) return;

        try {
            playlistItems = await getPlaylistItems();

            const position = document.getElementById('ndpm-position');
            position.max = playlistItems.length;
            position.placeholder = `1–${playlistItems.length}`;

            const result = getPlaylistTable();
            const rowCount = result ? result.rows.length : 0;

            setStatus(
                `${selectedPlaylist.Name}: ${playlistItems.length} tracks`
            );

            if (rowCount && rowCount !== playlistItems.length) {
                setStatus(
                    `Warning: browser shows ${rowCount} rows, API has ${playlistItems.length}. Moving is disabled until they match.`,
                    true
                );
            }
        } catch (error) {
            setStatus(error.message, true);
        }
    }

    async function loadPlaylists() {
        const data = await request(
            '/Items?IncludeItemTypes=Playlist&Limit=10000'
        );

        playlists = data.Items || [];

        const select = document.getElementById('ndpm-playlist');
        select.innerHTML = '<option value="">Select a playlist...</option>';

        playlists.forEach((playlist, index) => {
            const option = document.createElement('option');
            option.value = index;
            option.textContent = playlist.Name;
            select.appendChild(option);
        });

        // Prefer the playlist currently being viewed.
        // Otherwise restore the previously selected playlist.
        const match = findMatchingPlaylist();
        const savedId = localStorage.getItem(PLAYLIST_KEY);

        selectedPlaylist =
            match ||
            playlists.find(playlist => playlist.Id === savedId) ||
            null;

        if (selectedPlaylist) {
            const index = playlists.indexOf(selectedPlaylist);
            select.value = String(index);

            localStorage.setItem(PLAYLIST_KEY, selectedPlaylist.Id);
            await loadPlaylist();
        } else {
            setStatus('Choose the playlist you are viewing.');
        }
    }

    async function moveTrack() {
        if (!selectedPlaylist || selectedIndex === null) return;

        const position = document.getElementById('ndpm-position');
        const destination = Number(position.value);

        if (
            !Number.isInteger(destination) ||
            destination < 1 ||
            destination > playlistItems.length
        ) {
            setStatus(`Enter a position between 1 and ${playlistItems.length}.`, true);
            return;
        }

        if (destination === selectedIndex + 1) {
            setStatus('Track is already in that position.');
            return;
        }

        const result = getPlaylistTable();

        if (!result || result.rows.length !== playlistItems.length) {
            setStatus('The visible playlist and API list do not match. Move cancelled.', true);
            return;
        }

        const rowText = normalize(result.rows[selectedIndex].innerText);
        const itemName = normalize(playlistItems[selectedIndex].Name);

        if (!rowText.includes(itemName)) {
            setStatus('Selected row does not match the API track. Move cancelled.', true);
            return;
        }

        const item = playlistItems[selectedIndex];

        const button = document.getElementById('ndpm-move');
        button.disabled = true;
        setStatus('Moving track...');

        try {
            // Refresh the API list immediately before moving.
            const currentItems = await getPlaylistItems();

            if (currentItems.length !== playlistItems.length) {
                throw new Error('Playlist changed since selection. Refresh and try again.');
            }

            const currentItem = currentItems[selectedIndex];

            if (currentItem.Name !== item.Name) {
                throw new Error('Playlist order changed since selection. Refresh and try again.');
            }

            // API uses zero-based destination indexes.
            await request(
                `/Playlists/${encodeURIComponent(selectedPlaylist.Id)}` +
                `/Items/${encodeURIComponent(currentItem.PlaylistItemId)}` +
                `/Move/${destination - 1}`,
                { method: 'POST' }
            );

            setStatus('Move successful. Refreshing playlist...');

            // Return to the same playlist through Navidrome's SPA router.
            // This avoids a full page reload and Firefox's leave-page warning.
            const currentHash = location.hash;

            activeHash = '';
            location.hash = '#/';

            setTimeout(() => {
                location.hash = currentHash;
            }, 150);

        } catch (error) {
            setStatus(error.message, true);
            button.disabled = false;
        }
    }

    function createPanel() {
        if (document.getElementById('ndpm-panel')) return;

        const style = document.createElement('style');
        style.textContent = `
            #ndpm-panel {
                position: fixed;
                top: 85px;
                right: 20px;
                width: 340px;
                z-index: 99999;
                background: #252525;
                color: #eee;
                border: 1px solid #555;
                border-radius: 8px;
                padding: 14px;
                box-shadow: 0 4px 16px #0009;
                font: 13px Arial, sans-serif;
            }
            #ndpm-panel input, #ndpm-panel select {
                box-sizing: border-box;
                width: 100%;
                padding: 7px;
                margin: 5px 0 10px;
                background: #333;
                color: white;
                border: 1px solid #666;
                border-radius: 4px;
            }
            #ndpm-panel button {
                padding: 8px 12px;
                border: 0;
                border-radius: 4px;
                cursor: pointer;
                background: #3985c6;
                color: white;
            }
            #ndpm-panel button:disabled {
                opacity: .4;
                cursor: not-allowed;
            }
            #ndpm-panel .ndpm-label {
                display: block;
                margin-top: 8px;
                font-weight: bold;
            }
            #ndpm-selected {
                overflow-wrap: anywhere;
                margin: 8px 0;
                padding: 8px;
                background: #383838;
                border-radius: 4px;
            }
            #ndpm-status {
                margin-top: 10px;
                min-height: 18px;
                overflow-wrap: anywhere;
            }
            #ndpm-panel .ndpm-heading {
                font-size: 15px;
                font-weight: bold;
                margin-bottom: 10px;
                cursor: grab;
                user-select: none;
                touch-action: none;
            }
            #ndpm-panel .ndpm-heading:active {
                cursor: grabbing;
            }
            tr.ndpm-selected {
                outline: 2px solid #3985c6 !important;
                outline-offset: -2px;
                background: rgba(57,133,198,.22) !important;
            }
        `;
        document.head.appendChild(style);

        const panel = document.createElement('div');
        panel.id = 'ndpm-panel';

        panel.innerHTML = `
            <div class="ndpm-heading">Playlist Mover</div>

            <div id="ndpm-login">
                <label class="ndpm-label">Navidrome username</label>
                <input id="ndpm-user" autocomplete="username">

                <label class="ndpm-label">Navidrome password</label>
                <input id="ndpm-pass" type="password" autocomplete="current-password">

                <button id="ndpm-connect">Connect</button>
            </div>

            <div id="ndpm-controls" style="display:none">
                <label class="ndpm-label">Playlist</label>
                <select id="ndpm-playlist"></select>

                <label class="ndpm-label">Selected track</label>
                <div id="ndpm-selected">No track selected</div>

                <label class="ndpm-label">Move to position</label>
                <input id="ndpm-position" type="number" min="1" step="1"
                    placeholder="Select a track first">

                <button id="ndpm-move" disabled>Move track</button>
                <button id="ndpm-refresh" style="margin-left:6px">Refresh</button>
            </div>

            <div id="ndpm-status">Connect to Navidrome to begin.</div>
        `;

        document.body.appendChild(panel);

        // Restore the panel's last saved position, if one exists.
        try {
            const savedPosition = JSON.parse(localStorage.getItem(POSITION_KEY));
            if (
                savedPosition &&
                Number.isFinite(savedPosition.left) &&
                Number.isFinite(savedPosition.top)
            ) {
                panel.style.left = `${savedPosition.left}px`;
                panel.style.top = `${savedPosition.top}px`;
                panel.style.right = 'auto';
            }
        } catch (error) {
            localStorage.removeItem(POSITION_KEY);
        }

        // Drag the panel by its heading.
        const heading = panel.querySelector('.ndpm-heading');
        let dragOffset = null;

        heading.addEventListener('pointerdown', event => {
            if (event.button !== 0) return;

            const rect = panel.getBoundingClientRect();
            dragOffset = {
                x: event.clientX - rect.left,
                y: event.clientY - rect.top
            };

            panel.style.left = `${rect.left}px`;
            panel.style.top = `${rect.top}px`;
            panel.style.right = 'auto';

            heading.setPointerCapture(event.pointerId);
            event.preventDefault();
        });

        heading.addEventListener('pointermove', event => {
            if (!dragOffset) return;

            const maxLeft = Math.max(0, window.innerWidth - panel.offsetWidth);
            const maxTop = Math.max(0, window.innerHeight - panel.offsetHeight);

            const left = Math.max(0, Math.min(maxLeft, event.clientX - dragOffset.x));
            const top = Math.max(0, Math.min(maxTop, event.clientY - dragOffset.y));

            panel.style.left = `${left}px`;
            panel.style.top = `${top}px`;
        });

        const finishDragging = () => {
            if (!dragOffset) return;

            localStorage.setItem(POSITION_KEY, JSON.stringify({
                left: panel.offsetLeft,
                top: panel.offsetTop
            }));

            dragOffset = null;
        };

        heading.addEventListener('pointerup', finishDragging);
        heading.addEventListener('pointercancel', finishDragging);

        document.getElementById('ndpm-connect').addEventListener('click', async () => {
            const username = document.getElementById('ndpm-user').value;
            const password = document.getElementById('ndpm-pass').value;

            if (!username || !password) {
                setStatus('Enter your username and password.', true);
                return;
            }

            try {
                await authenticate(username, password);
                document.getElementById('ndpm-pass').value = '';
                document.getElementById('ndpm-login').style.display = 'none';
                document.getElementById('ndpm-controls').style.display = 'block';
                await loadPlaylists();
            } catch (error) {
                sessionStorage.removeItem(TOKEN_KEY);
                token = null;
                setStatus(error.message, true);
            }
        });

        document.getElementById('ndpm-playlist').addEventListener('change', async event => {
            const index = event.target.value;
            selectedPlaylist = index === '' ? null : playlists[Number(index)];

            if (selectedPlaylist) {
                localStorage.setItem(PLAYLIST_KEY, selectedPlaylist.Id);
            } else {
                localStorage.removeItem(PLAYLIST_KEY);
            }

            await loadPlaylist();
        });

        document.getElementById('ndpm-move').addEventListener('click', moveTrack);
        document.getElementById('ndpm-refresh').addEventListener('click', loadPlaylist);

        if (token) {
            document.getElementById('ndpm-login').style.display = 'none';
            document.getElementById('ndpm-controls').style.display = 'block';
        }
    }

    async function initialize() {
        if (!isPlaylistPage()) {
            activeHash = '';
            const panel = document.getElementById('ndpm-panel');
            if (panel) panel.style.display = 'none';
            return;
        }

        createPanel();

        const panel = document.getElementById('ndpm-panel');
        panel.style.display = 'block';

        if (activeHash === location.hash) return;
        activeHash = location.hash;

        if (token) {
            try {
                await loadPlaylists();
            } catch (error) {
                token = null;
                sessionStorage.removeItem(TOKEN_KEY);
                document.getElementById('ndpm-login').style.display = 'block';
                document.getElementById('ndpm-controls').style.display = 'none';
                setStatus(`Please reconnect: ${error.message}`, true);
            }
        }
    }

    // Row selection. Normal Navidrome playback is preserved.
    document.addEventListener('click', event => {
        if (!isPlaylistPage()) return;
        if (event.target.closest('#ndpm-panel')) return;

        const row = event.target.closest('tbody tr');
        if (!row) return;

        const result = getPlaylistTable();
        if (!result || !result.table.contains(row)) return;

        selectedIndex = result.rows.indexOf(row);
        if (selectedIndex < 0) return;

        updateHighlight();
        updateSelectionDisplay();
    });

    const observer = new MutationObserver(() => {
        updateHighlight();
    });

    observer.observe(document.body, {
        childList: true,
        subtree: true
    });

    window.addEventListener('hashchange', initialize);

    initialize();
})();

