// The configuration page: draws a form for the settings in config.json that
// aren't about the devices, and one for each device, from its entry and the
// defaults of its type; adds and removes devices; and saves the settings and
// devices together, once the admin confirms what saving will change. What
// the form doesn't show of an entry is saved as it was.
'use strict';

(function () {
  const page = document.getElementById('config');
  if (!page) {
    return;
  }
  const token = page.dataset.token;
  // The settings and devices as config.json has them, the settings'
  // defaults, and the device types (deviceTypes in the device manager).
  const data = JSON.parse(document.getElementById('config-data').textContent);
  const types = data.types;
  const defaults = data.defaults;
  let savedSettings = data.settings;
  let saved = data.devices;
  const general = document.getElementById('config-general');
  const list = document.getElementById('config-devices');
  const addButton = document.getElementById('config-add');
  const saveButton = document.getElementById('config-save');
  const errorLine = document.getElementById('config-error');
  const warningList = document.getElementById('config-warnings');
  const savedLine = document.getElementById('config-saved');

  // The settings that aren't about the devices, in order, their text, and
  // what they are: text, a time zone, yes or no, or a list.
  const SETTINGS = [
    ['AppName', 'Name', 'text'],
    ['AdminEmail', 'Administrator\'s email', 'text'],
    ['TimeZone', 'Time zone', 'zone'],
    ['DataFolder', 'Data folder', 'text'],
    ['Listen', 'Listening URLs', 'list'],
    ['RequireHTTPS', 'Require HTTPS', 'yesno'],
    ['TrustedProxies', 'Trusted proxies', 'list']
  ];

  // The words of the drivers' options, and their text.
  const OPTION_TEXT = {
    bus: 'I2C bus', address: 'Address', chip: 'Chip', device: 'Sensor',
    value: 'Value', type: 'Measurement type', unit: 'Unit', min: 'Minimum',
    max: 'Maximum'
  };

  // The settings of a measurement, in order, and their text.
  const MEASUREMENT_SETTINGS = [
    ['Name', 'Name'], ['Unit', 'Unit'], ['Format', 'Format'],
    ['Minimum', 'Minimum'], ['Maximum', 'Maximum'],
    ['WarningMinimum', 'Warning minimum'],
    ['WarningMaximum', 'Warning maximum'],
    ['ErrorMinimum', 'Error minimum'], ['ErrorMaximum', 'Error maximum']
  ];

  // The settings that are text; the others are numbers.
  const TEXT_SETTINGS = ['Name', 'Unit', 'Format'];

  // A pump's limits, and their text.
  const LIMITS = [
    ['Dose', 'Largest dose (mL)'], ['Day', 'Most in any 24 hours (mL)']
  ];

  function clone(value) {
    return JSON.parse(JSON.stringify(value));
  }

  function isObject(value) {
    return value !== null && typeof value === 'object' && !Array.isArray(value);
  }

  // A number, if the text is one, so that it is saved as a number. Other text
  // is saved as it is, and the check says what is wrong with it.
  function number(text) {
    return /^[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?$/.test(text)
      ? Number(text) : text;
  }

  function element(tag, properties, ...children) {
    const node = document.createElement(tag);
    Object.assign(node, properties || {});
    node.append(...children);
    return node;
  }

  function input(className, value, placeholder) {
    return element('input', {
      className: className, value: value === undefined ? '' : String(value),
      placeholder: placeholder === undefined ? '' : String(placeholder)
    });
  }

  // Set a text setting of an entry, or remove it if the field is empty.
  function setText(entry, key, text) {
    text = text.trim();
    if (text === '') {
      delete entry[key];
    }
    else {
      entry[key] = text;
    }
  }

  function showProblems(error, warnings) {
    errorLine.textContent = error ? error.message : '';
    warningList.replaceChildren(...(warnings || []).map(function (text) {
      return element('li', { textContent: text });
    }));
  }

  // Draw the form of the settings that aren't about the devices.
  function drawSettings() {
    const body = element('div', { className: 'card-body' },
      element('h2', { className: 'h4', textContent: 'General' }));
    SETTINGS.forEach(function ([word, text, kind]) {
      const value = savedSettings[word];
      const field = kind === 'yesno'
        ? choiceField(word, value, [[true, 'Yes'], [false, 'No']],
          ' (not supported)')
        : kind === 'zone' ? choiceField(word, value,
          data.timeZones.map(function (zone) { return [zone, zone]; }), '')
        : input('form-control d-inline-block w-auto config-general',
          value === null ? undefined
            : Array.isArray(value) ? value.join(', ') : value,
          defaults[word] === undefined ? undefined
            : settingValue(word, defaults[word]));
      field.dataset.setting = word;
      field.drawn = field.value;
      body.append(element('label', { className: 'me-2 mb-2' }, text + ' ',
        field));
    });
    general.replaceChildren(element('div', { className: 'card mb-3' }, body));
  }

  // A choice of the default, or one of the values given with their text. A
  // value that is none of them is shown, with the note, and kept unless one
  // is chosen. If it can't be used, the check says so.
  function choiceField(word, value, choices, note) {
    const field = element('select', {
      className: 'form-select d-inline-block w-auto config-general'
    });
    const known = value === null || choices.some(function ([choice]) {
      return choice === value;
    });
    const options = [
      ['', 'Default (' + settingValue(word, defaults[word]) + ')']
    ].concat(known ? [] : [['other', String(value) + note]], choices);
    options.forEach(function ([name, text]) {
      field.append(element('option', {
        value: String(name), textContent: text
      }));
    });
    field.value = value === null ? '' : known ? String(value) : 'other';
    return field;
  }

  // The settings in the form, each null if its field is empty, which takes
  // it out of config.json. One that wasn't changed is as config.json has it,
  // so that a single address isn't saved as a list of one.
  function settings() {
    const result = {};
    general.querySelectorAll('.config-general').forEach(function (field) {
      const word = field.dataset.setting;
      const kind = setting(word)[2];
      const text = field.value.trim();
      if (field.value === field.drawn) {
        result[word] = savedSettings[word];
      }
      else if (text === '') {
        result[word] = null;
      }
      else if (kind === 'yesno') {
        result[word] = text === 'true';
      }
      else if (kind === 'list') {
        result[word] = text.split(/[\s,]+/).filter(Boolean);
      }
      else {
        result[word] = text;
      }
    });
    return result;
  }

  // The entry of a setting in SETTINGS.
  function setting(word) {
    return SETTINGS.find(function ([w]) { return w === word; });
  }

  // The text of a setting.
  function settingText(word) {
    return setting(word)[1];
  }

  // The text of a setting's value.
  function settingValue(word, value) {
    if (setting(word)[2] === 'yesno') {
      return value ? 'yes' : 'no';
    }
    const text = Array.isArray(value) ? value.join(', ') : value;
    return text === undefined || text === '' ? 'none' : String(text);
  }

  // What saving does to each of the settings given.
  function settingChanges(words, sent) {
    return words.map(function (word) {
      if (sent[word] !== null) {
        return settingText(word) + ' to ' + settingValue(word, sent[word]);
      }
      return settingText(word) + ' to ' + settingValue(word, defaults[word]) +
        (defaults[word] === undefined ? '' : ', the default');
    });
  }

  // A card with a device's form. A new device's key can be typed; a saved
  // device's is fixed. The card keeps the entry, so that what the form
  // doesn't show is kept.
  function deviceCard(key, entry, isNew) {
    const card = element('div', { className: 'card mb-3 config-device' });
    card.key = key;
    card.isNew = isNew;
    card.base = isObject(entry) ? clone(entry) : {};
    drawCard(card);
    return card;
  }

  // Draw a card's form from its entry, for the entry's type.
  function drawCard(card) {
    const entry = card.base;
    const type = types[entry.Type];
    const body = element('div', { className: 'card-body' });
    if (card.isNew) {
      card.keyInput = input('form-control d-inline-block w-auto', card.key);
      body.append(element('label', { className: 'me-2 mb-2' },
        'Key, in its address and the name of its data folder ',
        card.keyInput));
    }
    else {
      body.append(element('h2', { className: 'h4', textContent: card.key }));
    }

    const typeSelect = element('select', {
      className: 'form-select d-inline-block w-auto config-type'
    });
    Object.keys(types).sort().forEach(function (name) {
      typeSelect.append(element('option', { value: name, textContent: name }));
    });
    if (!type) {
      typeSelect.prepend(element('option', {
        value: entry.Type === undefined ? '' : String(entry.Type),
        textContent: (entry.Type === undefined ? 'No type' : entry.Type) +
          ' (not supported)'
      }));
    }
    typeSelect.value = entry.Type === undefined ? '' : String(entry.Type);
    typeSelect.addEventListener('change', function () {
      changeType(card);
    });
    const nameInput = input('form-control d-inline-block w-auto config-name',
      entry.Name, card.key);
    body.append(element('div', { className: 'mb-2' },
      element('label', { className: 'me-2' }, 'Type ', typeSelect),
      element('label', { className: 'me-2' }, 'Name ', nameInput)));

    if (type) {
      const options = Array.isArray(entry.Options) ? entry.Options : [];
      const optionFields = element('div', { className: 'mb-2' });
      type.Options.forEach(function (word, i) {
        optionFields.append(element('label', { className: 'me-2' },
          (OPTION_TEXT[word] || word) + ' ',
          input('form-control d-inline-block w-auto config-option',
            options[i])));
      });
      body.append(optionFields);

      const names = Object.keys(type.Measurements).sort();
      if (names.length) {
        const measurements = isObject(entry.Measurements)
          ? entry.Measurements : {};
        const dashboard = Array.isArray(entry.Dashboard)
          ? entry.Dashboard : type.Dashboard;
        const head = element('tr', {},
          element('th', { textContent: 'Measurement' }),
          element('th', { textContent: 'On the dashboard' }),
          ...MEASUREMENT_SETTINGS.map(function ([, text]) {
            return element('th', { textContent: text });
          }));
        const rows = names.map(function (name) {
          const given = isObject(measurements[name]) ? measurements[name] : {};
          const defaults = type.Measurements[name];
          const row = element('tr', {},
            element('td', { textContent: name }),
            element('td', {}, element('input', {
              type: 'checkbox', className: 'form-check-input config-dashboard',
              checked: dashboard.includes(name)
            })),
            ...MEASUREMENT_SETTINGS.map(function ([word]) {
              const field = input('form-control form-control-sm config-setting',
                given[word], defaults[word]);
              field.dataset.setting = word;
              return element('td', {}, field);
            }));
          row.dataset.measurement = name;
          return row;
        });
        body.append(element('div', { className: 'table-responsive' },
          element('table', { className: 'table table-sm' },
            element('thead', {}, head), element('tbody', {}, ...rows))));
      }

      if (type.Dispense) {
        const limits = isObject(entry.Limits) ? entry.Limits : {};
        const limitFields = element('div', { className: 'mb-2' }, 'Limits: ');
        LIMITS.forEach(function ([word, text]) {
          const field = input('form-control d-inline-block w-auto config-limit',
            limits[word]);
          field.dataset.limit = word;
          limitFields.append(element('label', { className: 'me-2' },
            text + ' ', field));
        });
        body.append(limitFields);
      }

      if (type.FlowMeterTypes) {
        body.append(flowMeterFields(entry, type));
      }
    }

    const removeButton = element('button', {
      type: 'button', className: 'btn btn-outline-danger btn-sm',
      textContent: 'Remove'
    });
    removeButton.addEventListener('click', function () {
      card.remove();
    });
    body.append(removeButton);
    card.dataset.type = type ? entry.Type : '';
    card.replaceChildren(body);
  }

  // A row of a flow meter's K values: a volume and a number of pulses, or a
  // flow rate and a pulse rate.
  function kValueRow(pair) {
    pair = Array.isArray(pair) ? pair : [];
    const removeButton = element('button', {
      type: 'button', className: 'btn btn-outline-secondary btn-sm',
      textContent: 'Remove'
    });
    const row = element('div', { className: 'mb-1 config-kvalue' },
      input('form-control d-inline-block w-auto me-2 config-k-volume',
        pair[0], 'Volume or flow rate'),
      input('form-control d-inline-block w-auto me-2 config-k-pulses',
        pair[1], 'Pulses or pulse rate (Hz)'),
      removeButton);
    removeButton.addEventListener('click', function () {
      row.remove();
    });
    return row;
  }

  // The fields of a flow meter: one of the types the device knows, or K
  // values. One is needed; until it is chosen, the check refuses the device.
  // Both are refused too, and are kept as they are unless one is chosen.
  function flowMeterFields(entry, type) {
    const meterSelect = element('select', {
      className: 'form-select d-inline-block w-auto config-meter'
    });
    meterSelect.append(element('option', {
      value: '', textContent: 'Choose one', disabled: true, hidden: true
    }));
    type.FlowMeterTypes.forEach(function (name) {
      meterSelect.append(element('option', {
        value: name, textContent: name + ' inch'
      }));
    });
    meterSelect.append(element('option', {
      value: 'k', textContent: 'K values'
    }));
    const hasType = entry.FlowMeterType !== undefined;
    const hasK = entry.KValues !== undefined;
    if (hasType && hasK) {
      meterSelect.append(element('option', {
        value: 'both', textContent: 'A type and K values (both are ignored)'
      }));
      meterSelect.value = 'both';
    }
    else if (hasK) {
      meterSelect.value = 'k';
    }
    else if (hasType) {
      if (!type.FlowMeterTypes.includes(entry.FlowMeterType)) {
        meterSelect.append(element('option', {
          value: String(entry.FlowMeterType),
          textContent: entry.FlowMeterType + ' (not supported)'
        }));
      }
      meterSelect.value = String(entry.FlowMeterType);
    }
    else {
      // Chosen here, as a browser otherwise chooses the first option that
      // isn't disabled.
      meterSelect.value = '';
    }
    const rows = element('div', {},
      ...(Array.isArray(entry.KValues) ? entry.KValues : []).map(kValueRow));
    const addButton = element('button', {
      type: 'button', className: 'btn btn-outline-secondary btn-sm',
      textContent: 'Add a K value'
    });
    addButton.addEventListener('click', function () {
      rows.append(kValueRow());
    });
    const kFields = element('div', { className: 'mb-2' }, rows, addButton);
    kFields.hidden = meterSelect.value !== 'k';
    meterSelect.addEventListener('change', function () {
      kFields.hidden = meterSelect.value !== 'k';
    });
    return element('div', { className: 'mb-2' },
      element('label', { className: 'me-2 mb-2' }, 'Flow meter ', meterSelect),
      kFields);
  }

  // The key and the entry of a card's device, from its form and the entry it
  // was drawn from.
  function collect(card) {
    const entry = clone(card.base);
    // The type the fields were drawn for, which may have just been changed.
    const type = types[card.dataset.type];
    const typeValue = card.querySelector('.config-type').value;
    if (typeValue === '') {
      delete entry.Type;
    }
    else {
      entry.Type = typeValue;
    }
    setText(entry, 'Name', card.querySelector('.config-name').value);
    if (type) {
      const values = Array.from(card.querySelectorAll('.config-option'),
        function (field) { return number(field.value.trim()); });
      // Any options past the driver's are kept.
      const old = Array.isArray(card.base.Options) ? card.base.Options : [];
      if ('Options' in card.base ||
          values.some(function (v) { return v !== ''; })) {
        entry.Options = values.concat(old.slice(values.length));
      }

      const rows = Array.from(card.querySelectorAll('tr[data-measurement]'));
      if (entry.Measurements === undefined || isObject(entry.Measurements)) {
        const measurements = entry.Measurements || {};
        rows.forEach(function (row) {
          const name = row.dataset.measurement;
          if (name in measurements && !isObject(measurements[name])) {
            return;
          }
          const given = measurements[name] || {};
          row.querySelectorAll('.config-setting').forEach(function (field) {
            const word = field.dataset.setting;
            const text = field.value.trim();
            if (text === '') {
              delete given[word];
            }
            else {
              given[word] = TEXT_SETTINGS.includes(word) ? text : number(text);
            }
          });
          if (Object.keys(given).length) {
            measurements[name] = given;
          }
          else {
            delete measurements[name];
          }
        });
        if (Object.keys(measurements).length) {
          entry.Measurements = measurements;
        }
        else {
          delete entry.Measurements;
        }
      }

      if (rows.length && (entry.Dashboard === undefined ||
          Array.isArray(entry.Dashboard))) {
        const checked = rows.filter(function (row) {
          return row.querySelector('.config-dashboard').checked;
        }).map(function (row) { return row.dataset.measurement; });
        if (Array.isArray(entry.Dashboard)) {
          // In the order it had, keeping any that the type doesn't have.
          const old = entry.Dashboard;
          entry.Dashboard = old.filter(function (name) {
            return !(name in type.Measurements) || checked.includes(name);
          }).concat(checked.filter(function (name) {
            return !old.includes(name);
          }));
        }
        else if (checked.length !== type.Dashboard.length ||
            checked.some(function (name) {
              return !type.Dashboard.includes(name);
            })) {
          entry.Dashboard = checked;
        }
      }

      if (type.Dispense &&
          (entry.Limits === undefined || isObject(entry.Limits))) {
        const limits = entry.Limits || {};
        card.querySelectorAll('.config-limit').forEach(function (field) {
          const text = field.value.trim();
          if (text === '') {
            delete limits[field.dataset.limit];
          }
          else {
            limits[field.dataset.limit] = number(text);
          }
        });
        if (Object.keys(limits).length) {
          entry.Limits = limits;
        }
        else {
          delete entry.Limits;
        }
      }

      const meter = card.querySelector('.config-meter');
      if (meter && meter.value !== 'both') {
        delete entry.FlowMeterType;
        delete entry.KValues;
        if (meter.value === 'k') {
          entry.KValues = [];
          card.querySelectorAll('.config-kvalue').forEach(function (row) {
            const pair = ['.config-k-volume', '.config-k-pulses'].map(
              function (selector) {
                return number(row.querySelector(selector).value.trim());
              });
            if (pair[0] !== '' || pair[1] !== '') {
              entry.KValues.push(pair);
            }
          });
        }
        else if (meter.value !== '') {
          entry.FlowMeterType = meter.value;
        }
      }
    }
    const key = card.isNew ? card.keyInput.value.trim() : card.key;
    return [key, entry];
  }

  // Draw a card again for its new type, with what was typed, leaving out the
  // measurements, limits, and flow meter the new type doesn't have.
  function changeType(card) {
    const [key, entry] = collect(card);
    const type = types[entry.Type];
    if (type) {
      if (isObject(entry.Measurements)) {
        Object.keys(entry.Measurements).forEach(function (name) {
          if (!(name in type.Measurements)) {
            delete entry.Measurements[name];
          }
        });
        if (!Object.keys(entry.Measurements).length) {
          delete entry.Measurements;
        }
      }
      if (Array.isArray(entry.Dashboard)) {
        entry.Dashboard = entry.Dashboard.filter(function (name) {
          return name in type.Measurements;
        });
      }
      if (!type.Dispense) {
        delete entry.Limits;
      }
      if (!type.FlowMeterTypes) {
        delete entry.FlowMeterType;
        delete entry.KValues;
      }
    }
    card.key = key;
    card.base = entry;
    drawCard(card);
  }

  // The devices in the form, by key.
  function devices() {
    const result = Object.create(null);
    list.querySelectorAll('.config-device').forEach(function (card) {
      const [key, entry] = collect(card);
      if (key === '') {
        throw new Error('A new device needs a key.');
      }
      if (key in result) {
        throw new Error('Two devices have the key ' + key + '.');
      }
      result[key] = entry;
    });
    return result;
  }

  // What saving does, or did, to the devices.
  function changes(check, verbs) {
    const parts = [];
    ['added', 'changed', 'removed'].forEach(function (what, i) {
      if (check[what].length) {
        parts.push(verbs[i] + ' ' + check[what].join(', '));
      }
    });
    return parts.join('; ');
  }

  function draw() {
    drawSettings();
    list.replaceChildren(...Object.keys(saved).sort().map(function (key) {
      return deviceCard(key, saved[key], false);
    }));
  }

  addButton.addEventListener('click', function () {
    const card = deviceCard('', { Type: Object.keys(types).sort()[0] }, true);
    list.append(card);
    card.keyInput.focus();
  });

  saveButton.addEventListener('click', async function () {
    showProblems(null);
    savedLine.textContent = '';
    saveButton.disabled = true;
    try {
      const sentSettings = settings();
      const sent = devices();
      const fields = {
        settings: JSON.stringify(sentSettings), devices: JSON.stringify(sent)
      };
      const check = await sendRequest('/configure/check', token, fields);
      if (check.warnings.length) {
        showProblems(new Error('Nothing was saved, as the check found ' +
          'these problems:'), check.warnings);
        return;
      }
      const set = settingChanges(check.settings, sentSettings);
      const effect =
        changes(check, ['starts', 'restarts', 'stops and removes']);
      if (!window.confirm((check.logout ? check.logout + '. ' : '') +
          (set.length ? 'Saving sets ' + set.join('; ') + '. ' : '') +
          (check.settings.includes('DataFolder')
            ? 'Saving moves the data to the new folder. ' : '') +
          (effect ? 'Saving ' + effect + '.'
          : 'Saving starts, restarts, and stops no device.') + ' Save?')) {
        return;
      }
      const done = await sendRequest('/configure/save', token, fields);
      savedSettings = sentSettings;
      saved = sent;
      draw();
      const did = changes(done, ['started', 'restarted', 'stopped']);
      savedLine.textContent = 'Saved.' + (done.settings.length
        ? ' It set ' + done.settings.map(settingText).join(', ') + '.' : '') +
        (did ? ' It ' + did + '.' : '') +
        (done.settings.includes('Listen')
          ? ' Restart the service to listen on the new addresses.' : '') +
        (check.logout ? ' You are now logged out.' : '');
    }
    catch (error) {
      showProblems(error, error.answer && error.answer.warnings);
    }
    finally {
      saveButton.disabled = false;
    }
  });

  draw();
})();
