// The dosing page: dispenses a volume, a volume over a time, or a rate for a
// time, once the operator confirms it; pauses and stops; calibrates the pump,
// or clears its calibration; and shows the pump's state, what it has dosed in
// the last 24 hours, its total, and its calibration.
'use strict';

(function () {
  const page = document.getElementById ('dosing');
  if (!page) {
    return;
  }
  const name = page.dataset.name;
  const base = '/device/' + encodeURIComponent (page.dataset.device) +
    '/dose/';
  const token = page.dataset.token;
  // The pump's limit for 24 hours, or empty if it has none.
  const day = page.dataset.day;
  const errorLine = document.getElementById ('dosing-error');
  const stateCell = document.getElementById ('dosing-state');
  const lastCell = document.getElementById ('dosing-last');
  const dosedCell = document.getElementById ('dosing-dosed');
  const totalCell = document.getElementById ('dosing-total');
  const modeSelect = document.getElementById ('dosing-mode');
  const fields = Array.from (page.querySelectorAll ('.dosing-field'));
  const amountInput = document.getElementById ('dosing-amount');
  const rateInput = document.getElementById ('dosing-rate');
  const minutesInput = document.getElementById ('dosing-minutes');
  const dispenseButton = document.getElementById ('dosing-dispense');
  const pauseButton = document.getElementById ('dosing-pause');
  const stopButton = document.getElementById ('dosing-stop');
  const calibrationText = document.getElementById ('dosing-calibration');
  const measuredInput = document.getElementById ('dosing-measured');
  const calibrateButton = document.getElementById ('dosing-calibrate');
  const clearButton = document.getElementById ('dosing-clear');

  // The pump's calibration states.
  const CALIBRATIONS = [
    'Not calibrated', 'Calibrated by volume', 'Calibrated by volume over time',
    'Calibrated by both'
  ];

  // How often to ask for the pump's state while it is dispensing.
  const STATUS_MS = 2000;
  let statusTimer = null;

  // Send one of the page's requests, and return its answer (request.js).
  function send (request, values) {
    return sendRequest (base + request, token, values);
  }

  function showError (error) {
    errorLine.textContent = error ? error.message : '';
  }

  // Show only the fields that the chosen way of dosing takes.
  function showFields () {
    fields.forEach (function (field) {
      field.hidden =
        !field.dataset.modes.split (' ').includes (modeSelect.value);
    });
  }

  function showStatus (status) {
    let state = 'Not dispensing';
    if (status.paused) {
      state = 'Paused';
    }
    else if (status.dispensing) {
      state = 'Dispensing';
    }
    stateCell.textContent = state;
    lastCell.textContent = status.volume + ' mL';
    dosedCell.textContent = status.dosed + ' mL' +
      (day ? ' of ' + day + ' mL' : '');
    totalCell.textContent = status.total + ' mL';
    pauseButton.textContent = status.paused ? 'Carry on' : 'Pause';
    // The pump can only pause a dose, or carry on a paused one.
    pauseButton.disabled = !status.dispensing && !status.paused;
    calibrationText.textContent =
      CALIBRATIONS[status.calibration] || String (status.calibration);
  }

  // Ask for the pump's state, and again after a while if it is dispensing.
  async function refresh () {
    clearTimeout (statusTimer);
    try {
      const status = await send ('status');
      showStatus (status);
      if (status.dispensing && !status.paused) {
        statusTimer = setTimeout (refresh, STATUS_MS);
      }
    }
    catch (error) {
      showError (error);
    }
  }

  // The values of the chosen way of dosing, and the question that confirms
  // it.
  function dose () {
    const mode = modeSelect.value;
    const from = ' from ' + name + '?';
    if (mode === 'volume') {
      return [{ mode: mode, volume: amountInput.value },
        'Dispense ' + amountInput.value + ' mL' + from];
    }
    if (mode === 'time') {
      return [
        { mode: mode, volume: amountInput.value, minutes: minutesInput.value },
        'Dispense ' + amountInput.value + ' mL over ' + minutesInput.value +
          ' minutes' + from
      ];
    }
    return [
      { mode: mode, rate: rateInput.value, minutes: minutesInput.value },
      'Dispense ' + rateInput.value + ' mL a minute for ' +
        minutesInput.value + ' minutes' + from
    ];
  }

  // Send a request, then show the pump's state, whether or not it worked.
  async function act (request, values) {
    showError (null);
    try {
      await send (request, values);
    }
    catch (error) {
      showError (error);
    }
    refresh ();
  }

  dispenseButton.addEventListener ('click', async function () {
    const [values, question] = dose ();
    if (!window.confirm (question)) {
      return;
    }
    dispenseButton.disabled = true;
    await act ('dispense', values);
    dispenseButton.disabled = false;
  });

  pauseButton.addEventListener ('click', function () {
    act ('pause');
  });

  stopButton.addEventListener ('click', function () {
    act ('stop');
  });

  calibrateButton.addEventListener ('click', function () {
    act ('calibrate', { volume: measuredInput.value });
  });

  clearButton.addEventListener ('click', function () {
    if (window.confirm ('Clear the calibration of ' + name + '?')) {
      act ('calibrate', { clear: 1 });
    }
  });

  modeSelect.addEventListener ('change', showFields);
  showFields ();
  refresh ();
}) ();
