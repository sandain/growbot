// The calibration page: starts and finishes a calibration session, leads
// through the device's points in order, shows the live reading, and lists the
// backups, which it can restore. The server keeps no step state: the page
// knows which point is next.
'use strict';

(function () {
  const page = document.getElementById('calibration');
  if (!page) {
    return;
  }
  const base = '/device/' + encodeURIComponent(page.dataset.device) +
    '/calibrate/';
  const token = page.dataset.token;
  const statusLine = document.getElementById('calibration-status');
  const errorLine = document.getElementById('calibration-error');
  const startButton = document.getElementById('calibration-start');
  const finishButton = document.getElementById('calibration-finish');
  const clearButton = document.getElementById('calibration-clear');
  const modeSelect = document.getElementById('calibration-mode');
  const pointList = document.getElementById('calibration-points');
  const readingTable = document.getElementById('calibration-readings');
  const backupTable = document.getElementById('calibration-backups');
  const points = Array.from(pointList.querySelectorAll('.calibration-point'));

  // How often to measure, and how many readings to compare.
  const READING_MS = 2000;
  const KEPT_READINGS = 10;

  let calibrating = false;
  // The points of the chosen mode, in order, and the one that is next.
  let steps = [];
  let next = 0;
  // The latest readings of each measurement type, as written.
  let readings = {};
  let readingTimer = null;
  // Counts the sessions, so that a reading sent in one that has finished
  // doesn't carry on into the next.
  let session = 0;

  // Send a request, with the form token, and return its answer. An error
  // carries the HTTP status. A refusal of the role check is text, not JSON.
  async function send(request, fields) {
    const response = await fetch(base + request, {
      method: 'POST',
      headers: { 'X-CSRF-Token': token },
      body: new URLSearchParams(fields || {}),
      credentials: 'same-origin'
    });
    const text = await response.text();
    let answer;
    try {
      answer = JSON.parse(text);
    }
    catch (e) {
      answer = { error: text.trim() || response.statusText };
    }
    if (!response.ok) {
      const error = new Error(answer.error || response.statusText);
      error.status = response.status;
      throw error;
    }
    return answer;
  }

  function showError(error) {
    errorLine.textContent = error ? error.message : '';
  }

  function showStatus(status) {
    statusLine.textContent = status === null || status === undefined
      ? '' : 'Calibration status: ' + status;
  }

  // List the backups, newest first, each with a button that restores it
  // during a session.
  function showBackups(backups) {
    if (!backupTable || !backups) {
      return;
    }
    backupTable.textContent = '';
    backups.forEach(function (backup) {
      const row = backupTable.insertRow();
      row.insertCell().textContent = backup.time;
      row.insertCell().textContent = backup.user;
      row.insertCell().textContent = backup.change;
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'btn btn-outline-secondary btn-sm';
      button.textContent = 'Restore';
      button.disabled = !calibrating;
      button.addEventListener('click', function () {
        restore(backup);
      });
      row.insertCell().appendChild(button);
    });
  }

  // Restore a backup, then start the points again. The server backs up the
  // calibration first, so that the restore can be undone too.
  async function restore(backup) {
    if (!window.confirm('Restore the calibration saved at ' + backup.time +
        '?')) {
      return;
    }
    showError(null);
    try {
      const answer = await send('restore', { backup: backup.name });
      showStatus(answer.status);
      showBackups(answer.backups);
      chooseSteps();
    }
    catch (error) {
      showError(error);
    }
  }

  // Only the next point can be taken, and only during a session.
  function showSteps() {
    points.forEach(function (point) {
      const index = steps.indexOf(point);
      const enabled = calibrating && index === next;
      point.querySelectorAll('input, button').forEach(function (control) {
        control.disabled = !enabled;
      });
      point.classList.toggle('fw-bold', enabled);
    });
  }

  // The points of the chosen mode, in its order; without modes, all of them.
  // A mode may be chosen before or during a session, which starts again at
  // its first point.
  function chooseSteps() {
    if (!modeSelect) {
      steps = points;
    }
    else {
      const option = modeSelect.selectedOptions[0];
      const words = option && option.value ? option.dataset.points.split(' ') : [];
      steps = words.map(function (word) {
        return points.find(function (point) {
          return point.dataset.point === word;
        });
      }).filter(Boolean);
      points.forEach(function (point) {
        point.hidden = !steps.includes(point);
      });
      steps.forEach(function (point) {
        pointList.appendChild(point);
      });
    }
    next = 0;
    points.forEach(function (point) {
      point.querySelector('.calibration-answer').textContent = '';
    });
    showSteps();
  }

  function setCalibrating(on) {
    calibrating = on;
    startButton.disabled = on;
    finishButton.disabled = !on;
    if (clearButton) {
      clearButton.disabled = !on;
    }
    if (backupTable) {
      backupTable.querySelectorAll('button').forEach(function (button) {
        button.disabled = !on;
      });
    }
    showSteps();
    if (on) {
      session++;
      readings = {};
      readingTable.textContent = '';
      measure(session);
    }
    else {
      clearTimeout(readingTimer);
    }
  }

  // The digits after the decimal point in a reading, as written.
  function decimals(value) {
    const match = String(value).match(/\.(\d+)/);
    return match ? match[1].length : 0;
  }

  // Show each type's latest reading, and how much its last readings vary.
  function showReading(reading) {
    readingTable.textContent = '';
    Object.keys(reading).sort().forEach(function (type) {
      const kept = readings[type] = (readings[type] || []).concat(
        [reading[type].value]).slice(-KEPT_READINGS);
      const numbers = kept.map(Number).filter(function (n) {
        return !isNaN(n);
      });
      const row = readingTable.insertRow();
      row.insertCell().textContent = type;
      row.insertCell().textContent =
        reading[type].value + ' ' + (reading[type].unit || '');
      const varies = row.insertCell();
      if (numbers.length > 1) {
        const places = Math.max.apply(null, kept.map(decimals));
        varies.textContent = 'varies by ' +
          (Math.max.apply(null, numbers) - Math.min.apply(null, numbers))
            .toFixed(places) +
          ' over the last ' + numbers.length + ' readings';
      }
    });
  }

  // Measure, then again after a while, until the session ends. A lost
  // session or login ends it here too.
  async function measure(current) {
    let answer;
    let failure;
    try {
      answer = await send('reading');
    }
    catch (error) {
      failure = error;
    }
    if (current !== session || !calibrating) {
      return;
    }
    if (failure) {
      showError(failure);
      if ([401, 403, 409].includes(failure.status)) {
        setCalibrating(false);
        return;
      }
    }
    else {
      showReading(answer.reading);
    }
    readingTimer = setTimeout(measure, READING_MS, current);
  }

  startButton.addEventListener('click', async function () {
    showError(null);
    startButton.disabled = true;
    try {
      const answer = await send('start');
      showStatus(answer.status);
      showBackups(answer.backups);
      chooseSteps();
      setCalibrating(true);
    }
    catch (error) {
      showError(error);
      startButton.disabled = false;
    }
  });

  finishButton.addEventListener('click', async function () {
    showError(null);
    try {
      await send('finish');
    }
    catch (error) {
      showError(error);
    }
    setCalibrating(false);
  });

  if (clearButton) {
    clearButton.addEventListener('click', async function () {
      if (!window.confirm('Clear the calibration of ' + page.dataset.device +
          '?')) {
        return;
      }
      showError(null);
      try {
        const answer = await send('step', { point: 'clear' });
        showStatus(answer.status);
        showBackups(answer.backups);
        chooseSteps();
      }
      catch (error) {
        showError(error);
      }
    });
  }

  if (modeSelect) {
    modeSelect.addEventListener('change', chooseSteps);
  }

  // Take the next point. On an error, it stays the next one.
  points.forEach(function (point) {
    point.querySelector('button').addEventListener('click', async function () {
      const fields = { point: point.dataset.point };
      const input = point.querySelector('input');
      if (input) {
        fields.value = input.value;
      }
      showError(null);
      point.querySelectorAll('input, button').forEach(function (control) {
        control.disabled = true;
      });
      try {
        const answer = await send('step', fields);
        showStatus(answer.status);
        showBackups(answer.backups);
        point.querySelector('.calibration-answer').textContent = 'done';
        next++;
      }
      catch (error) {
        showError(error);
      }
      showSteps();
    });
  });

  if (backupTable) {
    showBackups(JSON.parse(backupTable.dataset.backups));
  }
})();
