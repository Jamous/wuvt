
// ==UserScript==
// @name         Navidrome Running Total - Show
// @namespace    http://tampermonkey.net/
// @version      1.9
// @description  Adds cumulative air time to Navidrome playlists
// @match        https://music.mylilserver.net/app/*
// @run-at       document-idle
// @grant        none
// ==/UserScript==

(function () {
    'use strict';

    // ===== SHOW CONFIGURATION =====
    const SHOW_START = '7:00:00 PM';
    // ==============================

    const parseStartTime = (time) => {
        const match = time.trim().match(
            /^(\d{1,2}):(\d{2}):(\d{2})\s*(AM|PM)$/i
        );

        if (!match) {
            throw new Error('Invalid SHOW_START format. Use h:mm:ss AM/PM');
        }

        let [, hour, minute, second, ampm] = match;

        hour = Number(hour);
        minute = Number(minute);
        second = Number(second);
        ampm = ampm.toUpperCase();

        if (hour < 1 || hour > 12 ||
            minute > 59 || second > 59) {
            throw new Error('Invalid SHOW_START time.');
        }

        return (
            (hour % 12 + (ampm === 'PM' ? 12 : 0)) * 3600
            + minute * 60
            + second
        );
    };

    const startSeconds = parseStartTime(SHOW_START);

    const formatTime = (totalSeconds) => {
        const time = ((totalSeconds % 86400) + 86400) % 86400;

        const hour24 = Math.floor(time / 3600);
        const minute = Math.floor((time % 3600) / 60);
        const second = time % 60;

        const ampm = hour24 >= 12 ? 'PM' : 'AM';
        const hour12 = hour24 % 12 || 12;

        return `${hour12}:${String(minute).padStart(2, '0')}:${String(second).padStart(2, '0')} ${ampm}`;
    };

    const isPlaylistPage = () =>
        /^#\/playlist\/[^/]+/.test(location.hash);

    const processTable = (table) => {
        if (!table) return;

        const headerRow = table.querySelector('thead tr');

        if (headerRow && !headerRow.querySelector('.cum-col')) {
            const th = document.createElement('th');

            th.className = 'cum-col MuiTableCell-root MuiTableCell-head MuiTableCell-sizeSmall';
            th.innerText = 'Air Time';
            th.style.textAlign = 'right';
            th.style.whiteSpace = 'nowrap';
            th.style.paddingLeft = '8px';
            th.style.paddingRight = '8px';

            headerRow.appendChild(th);
        }

        let runningSec = 0;

        table.querySelectorAll('tbody tr').forEach(row => {
            const cells = [...row.querySelectorAll('td:not(.cum-col)')];

            const timeCell = cells.find(td =>
                /^\d+:\d{2}(:\d{2})?$/.test(td.innerText.trim())
            );

            if (!timeCell) return;

            const parts = timeCell.innerText.trim().split(':').map(Number);

            const trackSec = parts.length === 3
                ? parts[0] * 3600 + parts[1] * 60 + parts[2]
                : parts[0] * 60 + parts[1];

            runningSec += trackSec;

            const airTime = formatTime(startSeconds + runningSec);

            let cumCell = row.querySelector('.cum-col');

            if (!cumCell) {
                cumCell = document.createElement('td');

                cumCell.className = 'cum-col MuiTableCell-root MuiTableCell-body MuiTableCell-sizeSmall';
                cumCell.style.textAlign = 'right';
                cumCell.style.whiteSpace = 'nowrap';
                cumCell.style.paddingLeft = '8px';
                cumCell.style.paddingRight = '8px';

                row.appendChild(cumCell);
            }

            if (cumCell.innerText !== airTime) {
                cumCell.innerText = airTime;
            }
        });
    };

    const run = () => {
        if (!isPlaylistPage()) return;

        document.querySelectorAll('table').forEach(processTable);
    };

    let timer;

    const observer = new MutationObserver(() => {
        clearTimeout(timer);
        timer = setTimeout(run, 150);
    });

    observer.observe(document.body, {
        childList: true,
        subtree: true
    });

    window.addEventListener('hashchange', run);

    run();

})();

