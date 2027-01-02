// The configuration page: draws a form for the settings in config.json that
// aren't about the devices, one for each device, from its entry and the
// defaults of its type, and one for each rule; adds and removes devices and
// rules; and saves them all together, once the admin confirms what saving
// will change. What the form doesn't show of an entry is saved as it was.
'use strict';

(function () {
  const page = document.getElementById ('config');
  if (!page) {
    return;
  }
  const token = page.dataset.token;
  // The settings and devices as config.json has them, the settings'
  // defaults, and the device types (deviceTypes in the device manager).
  const data = JSON.parse (document.getElementById ('config-data').textContent);
  const types = data.types;
  const defaults = data.defaults;
  let savedSettings = data.settings;
  let saved = data.devices;
  // The keys that a new device can't have.
  const usedKeys = new Set (data.usedKeys.concat (Object.keys (saved)));
  // The names of the devices, by key: also of those removed from the form.
  const names = Object.create (null);
  const general = document.getElementById ('config-general');
  const list = document.getElementById ('config-devices');
  const ruleList = document.getElementById ('config-rules');
  const addButton = document.getElementById ('config-add');
  const addRuleButton = document.getElementById ('config-add-rule');
  const saveButton = document.getElementById ('config-save');
  const errorLine = document.getElementById ('config-error');
  const warningList = document.getElementById ('config-warnings');
  const savedLine = document.getElementById ('config-saved');

  // The settings that aren't about the devices, in order, their text, and
  // what they are: text, a time zone, yes or no, or a list.
  const SETTINGS = [
    ['AppName', 'Name', 'text'],
    ['AdminEmail', "Administrator's email", 'text'],
    ['TimeZone', 'Time zone', 'zone'],
    ['DataFolder', 'Data folder', 'text'],
    ['Listen', 'Listening URLs', 'list'],
    ['RequireHTTPS', 'Require HTTPS', 'yesno'],
    ['TrustedProxies', 'Trusted proxies', 'list'],
    ['AutomaticResponses', 'Automatic responses', 'yesno']
  ];

  // The notes beside the settings that need one.
  const NOTES = {
    TimeZone: 'Changing it restarts every device.',
    DataFolder: 'The data is moved to a new folder, which must be empty or ' +
      'not exist yet. Every device restarts. Moving to another drive can ' +
      "take a while, and GrowBot doesn't answer until it is done.",
    Listen: 'Separated by commas. Changes apply when the service restarts.',
    TrustedProxies: 'Addresses or networks, separated by commas.',
    AutomaticResponses: 'If this is No, no rule doses or emails.'
  };

  // The words of the drivers' options, and their text.
  const OPTION_TEXT = {
    bus: 'I2C bus', address: 'Address', chip: 'Chip', device: 'Sensor',
    value: 'Value', type: 'Measurement type', unit: 'Unit', min: 'Minimum',
    max: 'Maximum', camera: 'Camera device', format: 'Pixel format',
    width: 'Width (pixels)', height: 'Height (pixels)',
    skip: 'Frames to drop', controls: 'Controls'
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

  // What a camera can show on the dashboard, and its text.
  const CAMERA_DASHBOARD = [['picture', 'Newest picture']];

  // A pump's limits, and their text.
  const LIMITS = [
    ['Dose', 'Largest dose (mL)'], ['Day', 'Most in any 24 hours (mL)']
  ];

  // The actions of a rule's responses, and their text.
  const ACTIONS = [
    ['EmailAdmin', 'Email the administrator'], ['Dispense', 'Dose from a pump']
  ];

  // The settings of a response that are numbers, and their text.
  const RESPONSE_NUMBERS = [
    ['Value', 'Volume (mL)'], ['Delay', 'Delay (seconds)']
  ];

  // The text of each setting that a warning can name.
  const FIELDS = Object.fromEntries (
    SETTINGS.concat (MEASUREMENT_SETTINGS, LIMITS, RESPONSE_NUMBERS));

  function clone (value) {
    return JSON.parse (JSON.stringify (value));
  }

  function isObject (value) {
    return value !== null && typeof value === 'object' &&
      !Array.isArray (value);
  }

  // A number, if the text is one, so that it is saved as a number. Other text
  // is saved as it is, and the check says what is wrong with it.
  function number (text) {
    if (/^[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?$/.test (text)) {
      return Number (text);
    }
    return text;
  }

  function element (tag, properties, ...children) {
    const node = document.createElement (tag);
    Object.assign (node, properties || {});
    node.append (...children);
    return node;
  }

  function input (className, value, placeholder) {
    return element ('input', {
      className: className, value: value === undefined ? '' : String (value),
      placeholder: placeholder === undefined ? '' : String (placeholder)
    });
  }

  // Set a text setting of an entry, or remove it if the field is empty.
  function setText (entry, key, text) {
    text = text.trim ();
    if (text === '') {
      delete entry[key];
    }
    else {
      entry[key] = text;
    }
  }

  // A warning with the names of the fields in place of their settings, which
  // are in braces.
  function warningText (text) {
    return text.replace (/\{(\w+)\}/g, function (all, word) {
      return FIELDS[word] || all;
    });
  }

  function showProblems (error, warnings) {
    errorLine.textContent = error ? error.message : '';
    warningList.replaceChildren (...(warnings || []).map (function (text) {
      return element ('li', { textContent: warningText (text) });
    }));
  }

  // Draw the form of the settings that aren't about the devices.
  function drawSettings () {
    const body = element ('div', { className: 'card-body' });
    SETTINGS.forEach (function ([word, text, kind]) {
      const value = savedSettings[word];
      let field;
      if (kind === 'yesno') {
        field = choiceField (word, value, [[true, 'Yes'], [false, 'No']],
          ' (not supported)');
      }
      else if (kind === 'zone') {
        field = choiceField (word, value,
          data.timeZones.map (function (zone) { return [zone, zone]; }), '');
      }
      else {
        let shown;
        if (value !== null) {
          shown = Array.isArray (value) ? value.join (', ') : value;
        }
        let placeholder;
        if (defaults[word] !== undefined) {
          placeholder = settingValue (word, defaults[word]);
        }
        field = input ('form-control config-general', shown, placeholder);
      }
      field.id = 'config-' + word;
      field.dataset.setting = word;
      field.drawn = field.value;
      body.append (element ('div', { className: 'row mb-2' },
        element ('label', {
          className: 'col-sm-3 col-form-label', htmlFor: field.id
        }, text),
        element ('div', { className: 'col-sm-4' }, field),
        element ('div', { className: 'col-sm-5 form-text' },
          NOTES[word] || '')));
    });
    general.replaceChildren (element ('div', { className: 'card mb-3' }, body));
  }

  // A choice of the default, or one of the values given with their text. A
  // value that is none of them is shown, with the note, and kept unless one
  // is chosen. If it can't be used, the check says so.
  function choiceField (word, value, choices, note) {
    const field = element ('select', {
      className: 'form-select config-general'
    });
    const known = value === null || choices.some (function ([choice]) {
      return choice === value;
    });
    const options = [
      ['', 'Default (' + settingValue (word, defaults[word]) + ')']
    ].concat (known ? [] : [['other', String (value) + note]], choices);
    options.forEach (function ([name, text]) {
      field.append (element ('option', {
        value: String (name), textContent: text
      }));
    });
    field.value = value === null ? '' : known ? String (value) : 'other';
    return field;
  }

  // The settings in the form, each null if its field is empty, which takes
  // it out of config.json. One that wasn't changed is as config.json has it,
  // so that a single address isn't saved as a list of one.
  function settings () {
    const result = {};
    general.querySelectorAll ('.config-general').forEach (function (field) {
      const word = field.dataset.setting;
      const kind = setting (word)[2];
      const text = field.value.trim ();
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
        result[word] = text.split (/[\s,]+/).filter (Boolean);
      }
      else {
        result[word] = text;
      }
    });
    result.Rules = rules ();
    return result;
  }

  // The entry of a setting in SETTINGS.
  function setting (word) {
    return SETTINGS.find (function ([w]) { return w === word; });
  }

  // The text of a setting. The rules have forms of their own.
  function settingText (word) {
    return word === 'Rules' ? 'Rules' : setting (word)[1];
  }

  // The text of a setting's value.
  function settingValue (word, value) {
    if (setting (word)[2] === 'yesno') {
      return value ? 'yes' : 'no';
    }
    const text = Array.isArray (value) ? value.join (', ') : value;
    return text === undefined || text === '' ? 'none' : String (text);
  }

  // What saving does to each of the settings given.
  function settingChanges (words, sent) {
    return words.map (function (word) {
      if (sent[word] !== null) {
        return settingText (word) + ' to ' + settingValue (word, sent[word]);
      }
      return settingText (word) + ' to ' + settingValue (word, defaults[word]) +
        (defaults[word] === undefined ? '' : ', the default');
    });
  }

  // Set the name of a device. Without one it is its key.
  function setName (key, name) {
    names[key] = name === undefined || name === '' ? key : String (name);
  }

  // The name of a device, or the key if there is no such device.
  function deviceName (key) {
    return key in names ? names[key] : key;
  }

  // Sort the keys of devices by name, as the server does.
  function sortByName (keys) {
    return keys.sort ().sort (function (a, b) {
      const [x, y] = [a, b].map (function (key) {
        return deviceName (key).toLowerCase ();
      });
      return x < y ? -1 : x > y ? 1 : 0;
    });
  }

  // The key of a new device: its type and the first number that isn't used.
  function newKey (type) {
    const inForm = Object.keys (formTypes ());
    let number = 0;
    let key;
    do {
      number++;
      key = type + '_' + String (number).padStart (2, '0');
    } while (usedKeys.has (key) || inForm.includes (key));
    return key;
  }

  // A card with a device's form, which opens when its line is clicked. The key
  // of a saved device is fixed. The card keeps the entry, so that what the form
  // doesn't show is kept.
  function deviceCard (key, entry, isNew) {
    const card = element ('details', {
      className: 'card mb-2 config-device', open: isNew
    });
    card.key = key;
    card.isNew = isNew;
    card.base = isObject (entry) ? clone (entry) : {};
    drawCard (card);
    return card;
  }

  // Draw a card's form from its entry, for the entry's type.
  function drawCard (card) {
    const entry = card.base;
    const type = types[entry.Type];
    setName (card.key, entry.Name);
    const heading = element ('h2', {
      className: 'h5 d-inline me-2', textContent: deviceName (card.key)
    });
    const body = element ('div', { className: 'card-body' });

    const typeSelect = element ('select', {
      className: 'form-select d-inline-block w-auto config-type'
    });
    Object.keys (types).sort ().forEach (function (name) {
      typeSelect.append (element ('option', {
        value: name, textContent: name
      }));
    });
    if (!type) {
      typeSelect.prepend (element ('option', {
        value: entry.Type === undefined ? '' : String (entry.Type),
        textContent: (entry.Type === undefined ? 'No type' : entry.Type) +
          ' (not supported)'
      }));
    }
    typeSelect.value = entry.Type === undefined ? '' : String (entry.Type);
    const line = element ('summary', { className: 'card-header' }, heading,
      element ('span', {
        className: 'text-muted',
        textContent: typeSelect.selectedOptions[0].textContent
      }));
    typeSelect.addEventListener ('change', function () {
      const oldKey = card.key;
      changeType (card);
      redrawRules (oldKey, card.key);
    });
    const nameInput = input ('form-control d-inline-block w-auto config-name',
      deviceName (card.key));
    nameInput.addEventListener ('change', function () {
      setName (card.key, nameInput.value.trim ());
      const name = deviceName (card.key);
      nameInput.value = name;
      heading.textContent = name;
      ruleList.querySelectorAll ('[data-word="Device"] option').forEach (
        function (option) {
          if (option.value === card.key) {
            option.textContent = name;
          }
        });
    });
    body.append (element ('div', { className: 'mb-2' },
      element ('label', { className: 'me-2' }, 'Type ', typeSelect),
      element ('label', { className: 'me-2' }, 'Name ', nameInput)));

    if (type) {
      const options = Array.isArray (entry.Options) ? entry.Options : [];
      const optionFields = element ('div', { className: 'mb-2' });
      type.Options.forEach (function (word, i) {
        optionFields.append (element ('label', { className: 'me-2' },
          (OPTION_TEXT[word] || word) + ' ',
          input ('form-control d-inline-block w-auto config-option',
            options[i])));
      });
      body.append (optionFields);

      let dashboard = type.Dashboard;
      if (Array.isArray (entry.Dashboard)) {
        dashboard = entry.Dashboard;
      }
      const names = Object.keys (type.Measurements).sort ();
      if (names.length) {
        let measurements = {};
        if (isObject (entry.Measurements)) {
          measurements = entry.Measurements;
        }
        const head = element ('tr', {},
          element ('th', { textContent: 'Measurement' }),
          element ('th', { textContent: 'On the dashboard' }),
          ...MEASUREMENT_SETTINGS.map (function ([, text]) {
            return element ('th', { textContent: text });
          }));
        const rows = names.map (function (name) {
          const given = isObject (measurements[name]) ? measurements[name] : {};
          const defaults = type.Measurements[name];
          const row = element ('tr', {},
            element ('td', { textContent: name }),
            element ('td', {}, dashboardBox (name, dashboard)),
            ...MEASUREMENT_SETTINGS.map (function ([word]) {
              const field = input (
                'form-control form-control-sm config-setting',
                given[word], defaults[word]
              );
              field.dataset.setting = word;
              return element ('td', {}, field);
            }));
          row.dataset.measurement = name;
          return row;
        });
        body.append (element ('div', { className: 'table-responsive' },
          element ('table', { className: 'table table-sm' },
            element ('thead', {}, head), element ('tbody', {}, ...rows))));
      }

      if (type.Capture) {
        const fields = element ('div', { className: 'mb-2' },
          'On the dashboard: ');
        CAMERA_DASHBOARD.forEach (function ([word, text]) {
          fields.append (element ('label', { className: 'me-2' },
            dashboardBox (word, dashboard), ' ' + text));
        });
        body.append (fields);
      }

      if (type.Dispense) {
        const limits = isObject (entry.Limits) ? entry.Limits : {};
        const limitFields = element ('div', { className: 'mb-2' }, 'Limits: ');
        LIMITS.forEach (function ([word, text]) {
          const field = input (
            'form-control d-inline-block w-auto config-limit', limits[word]
          );
          field.dataset.limit = word;
          limitFields.append (element ('label', { className: 'me-2' },
            text + ' ', field));
        });
        body.append (limitFields);
      }

      if (type.FlowMeterTypes) {
        body.append (flowMeterFields (entry, type));
      }
    }

    const removeButton = element ('button', {
      type: 'button', className: 'btn btn-outline-danger btn-sm',
      textContent: 'Remove'
    });
    removeButton.addEventListener ('click', function () {
      card.remove ();
      redrawRules ();
    });
    body.append (removeButton);
    card.dataset.type = type ? entry.Type : '';
    card.replaceChildren (line, body);
  }

  // A checkbox for showing something on the dashboard.
  function dashboardBox (word, dashboard) {
    const box = element ('input', {
      type: 'checkbox', className: 'form-check-input config-dashboard',
      checked: dashboard.includes (word)
    });
    box.dataset.dashboard = word;
    return box;
  }

  // A row of a flow meter's K values: a volume and a number of pulses, or a
  // flow rate and a pulse rate.
  function kValueRow (pair) {
    pair = Array.isArray (pair) ? pair : [];
    const removeButton = element ('button', {
      type: 'button', className: 'btn btn-outline-secondary btn-sm',
      textContent: 'Remove'
    });
    const row = element ('div', { className: 'mb-1 config-kvalue' },
      input ('form-control d-inline-block w-auto me-2 config-k-volume',
        pair[0], 'Volume or flow rate'),
      input ('form-control d-inline-block w-auto me-2 config-k-pulses',
        pair[1], 'Pulses or pulse rate (Hz)'),
      removeButton);
    removeButton.addEventListener ('click', function () {
      row.remove ();
    });
    return row;
  }

  // The fields of a flow meter: one of the types the device knows, or K
  // values. One is needed; until it is chosen, the check refuses the device.
  // Both are refused too, and are kept as they are unless one is chosen.
  function flowMeterFields (entry, type) {
    const meterSelect = element ('select', {
      className: 'form-select d-inline-block w-auto config-meter'
    });
    meterSelect.append (element ('option', {
      value: '', textContent: 'Choose one', disabled: true, hidden: true
    }));
    type.FlowMeterTypes.forEach (function (name) {
      meterSelect.append (element ('option', {
        value: name, textContent: name + ' inch'
      }));
    });
    meterSelect.append (element ('option', {
      value: 'k', textContent: 'K values'
    }));
    const hasType = entry.FlowMeterType !== undefined;
    const hasK = entry.KValues !== undefined;
    if (hasType && hasK) {
      meterSelect.append (element ('option', {
        value: 'both', textContent: 'A type and K values (both are ignored)'
      }));
      meterSelect.value = 'both';
    }
    else if (hasK) {
      meterSelect.value = 'k';
    }
    else if (hasType) {
      if (!type.FlowMeterTypes.includes (entry.FlowMeterType)) {
        meterSelect.append (element ('option', {
          value: String (entry.FlowMeterType),
          textContent: entry.FlowMeterType + ' (not supported)'
        }));
      }
      meterSelect.value = String (entry.FlowMeterType);
    }
    else {
      // Chosen here, as a browser otherwise chooses the first option that
      // isn't disabled.
      meterSelect.value = '';
    }
    const rows = element ('div', {},
      ...(Array.isArray (entry.KValues) ? entry.KValues : []).map (kValueRow));
    const addButton = element ('button', {
      type: 'button', className: 'btn btn-outline-secondary btn-sm',
      textContent: 'Add a K value'
    });
    addButton.addEventListener ('click', function () {
      rows.append (kValueRow ());
    });
    const kFields = element ('div', { className: 'mb-2' }, rows, addButton);
    kFields.hidden = meterSelect.value !== 'k';
    meterSelect.addEventListener ('change', function () {
      kFields.hidden = meterSelect.value !== 'k';
    });
    return element ('div', { className: 'mb-2' },
      element ('label', { className: 'me-2 mb-2' }, 'Flow meter ', meterSelect),
      kFields);
  }

  // The key and the entry of a card's device, from its form and the entry it
  // was drawn from.
  function collect (card) {
    const entry = clone (card.base);
    // The type the fields were drawn for, which may have just been changed.
    const type = types[card.dataset.type];
    const typeValue = card.querySelector ('.config-type').value;
    if (typeValue === '') {
      delete entry.Type;
    }
    else {
      entry.Type = typeValue;
    }
    setText (entry, 'Name', card.querySelector ('.config-name').value);
    if (type) {
      const values = Array.from (card.querySelectorAll ('.config-option'),
        function (field) { return number (field.value.trim ()); });
      // Any options past the driver's are kept.
      const old = Array.isArray (card.base.Options) ? card.base.Options : [];
      if ('Options' in card.base ||
          values.some (function (v) { return v !== ''; })) {
        entry.Options = values.concat (old.slice (values.length));
      }

      const rows = Array.from (card.querySelectorAll ('tr[data-measurement]'));
      if (entry.Measurements === undefined || isObject (entry.Measurements)) {
        const measurements = entry.Measurements || {};
        rows.forEach (function (row) {
          const name = row.dataset.measurement;
          if (name in measurements && !isObject (measurements[name])) {
            return;
          }
          const given = measurements[name] || {};
          row.querySelectorAll ('.config-setting').forEach (function (field) {
            const word = field.dataset.setting;
            const text = field.value.trim ();
            if (text === '') {
              delete given[word];
            }
            else if (TEXT_SETTINGS.includes (word)) {
              given[word] = text;
            }
            else {
              given[word] = number (text);
            }
          });
          if (Object.keys (given).length) {
            measurements[name] = given;
          }
          else {
            delete measurements[name];
          }
        });
        if (Object.keys (measurements).length) {
          entry.Measurements = measurements;
        }
        else {
          delete entry.Measurements;
        }
      }

      const boxes = Array.from (card.querySelectorAll ('.config-dashboard'));
      if (boxes.length && (entry.Dashboard === undefined ||
          Array.isArray (entry.Dashboard))) {
        const words = boxes.map (function (box) {
          return box.dataset.dashboard;
        });
        const checked = words.filter (function (word, i) {
          return boxes[i].checked;
        });
        if (Array.isArray (entry.Dashboard)) {
          // In the order it had, keeping any that the type doesn't have.
          const old = entry.Dashboard;
          entry.Dashboard = old.filter (function (name) {
            return !words.includes (name) || checked.includes (name);
          }).concat (checked.filter (function (name) {
            return !old.includes (name);
          }));
        }
        else if (checked.length !== type.Dashboard.length ||
            checked.some (function (name) {
              return !type.Dashboard.includes (name);
            })) {
          entry.Dashboard = checked;
        }
      }

      if (type.Dispense &&
          (entry.Limits === undefined || isObject (entry.Limits))) {
        const limits = entry.Limits || {};
        card.querySelectorAll ('.config-limit').forEach (function (field) {
          const text = field.value.trim ();
          if (text === '') {
            delete limits[field.dataset.limit];
          }
          else {
            limits[field.dataset.limit] = number (text);
          }
        });
        if (Object.keys (limits).length) {
          entry.Limits = limits;
        }
        else {
          delete entry.Limits;
        }
      }

      const meter = card.querySelector ('.config-meter');
      if (meter && meter.value !== 'both') {
        delete entry.FlowMeterType;
        delete entry.KValues;
        if (meter.value === 'k') {
          entry.KValues = [];
          card.querySelectorAll ('.config-kvalue').forEach (function (row) {
            const pair = ['.config-k-volume', '.config-k-pulses'].map (
              function (selector) {
                return number (row.querySelector (selector).value.trim ());
              });
            if (pair[0] !== '' || pair[1] !== '') {
              entry.KValues.push (pair);
            }
          });
        }
        else if (meter.value !== '') {
          entry.FlowMeterType = meter.value;
        }
      }
    }
    return [card.key, entry];
  }

  // Draw a card again for its new type, with what was typed, leaving out the
  // measurements, limits, and flow meter the new type doesn't have. A new
  // device gets a key of its new type.
  function changeType (card) {
    const [key, entry] = collect (card);
    const type = types[entry.Type];
    if (type) {
      if (isObject (entry.Measurements)) {
        Object.keys (entry.Measurements).forEach (function (name) {
          if (!(name in type.Measurements)) {
            delete entry.Measurements[name];
          }
        });
        if (!Object.keys (entry.Measurements).length) {
          delete entry.Measurements;
        }
      }
      if (Array.isArray (entry.Dashboard)) {
        entry.Dashboard = entry.Dashboard.filter (function (name) {
          return name in type.Measurements || (type.Capture &&
            CAMERA_DASHBOARD.some (function ([word]) {
              return word === name;
            }));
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
    if (card.isNew) {
      card.key = newKey (entry.Type);
      // A name that was the key stays the key.
      if (entry.Name === key) {
        delete entry.Name;
      }
    }
    card.base = entry;
    drawCard (card);
  }

  // The devices in the form, by key.
  function devices () {
    const result = Object.create (null);
    list.querySelectorAll ('.config-device').forEach (function (card) {
      const [key, entry] = collect (card);
      result[key] = entry;
    });
    return result;
  }

  // The types of the devices in the form, by key: also of those not saved
  // yet, and not of those removed, so that a rule can be changed with them.
  function formTypes () {
    const result = Object.create (null);
    list.querySelectorAll ('.config-device').forEach (function (card) {
      result[card.key] = types[card.dataset.type];
    });
    return result;
  }

  // The names of the measurements of a device in the form.
  function measurementsOf (key) {
    const type = formTypes ()[key];
    return type ? Object.keys (type.Measurements).sort () : [];
  }

  // A choice of a setting of a rule, from the values given with their text.
  // A value that is none of them is shown, and kept unless one is chosen: the
  // check says what is wrong with it.
  function ruleChoice (entry, word, choices) {
    const value = entry[word];
    const field = element ('select', {
      className: 'form-select d-inline-block w-auto'
    });
    if (value === undefined) {
      field.append (element ('option', {
        value: '', textContent: 'Choose one', disabled: true, hidden: true
      }));
    }
    else if (!choices.some (function ([choice]) { return choice === value; })) {
      field.append (element ('option', {
        value: String (value),
        textContent: (word === 'Device' ? deviceName (value) : value) +
          ' (not found)'
      }));
    }
    choices.forEach (function ([choice, text]) {
      field.append (element ('option', { value: choice, textContent: text }));
    });
    field.value = value === undefined ? '' : String (value);
    field.dataset.word = word;
    field.drawn = field.value;
    return field;
  }

  // A choice of a device of a rule, from the given keys.
  function deviceChoice (entry, keys) {
    return ruleChoice (entry, 'Device', sortByName (keys).map (function (key) {
      return [key, deviceName (key)];
    }));
  }

  // A number of a response, to type.
  function responseNumber (response, word) {
    const field =
      input ('form-control d-inline-block w-auto', response[word]);
    field.dataset.word = word;
    field.drawn = field.value;
    return field;
  }

  // Set the settings of an entry that were changed in its fields, or remove
  // those whose field is empty.
  function takeFields (entry, fields) {
    fields.querySelectorAll ('[data-word]').forEach (function (field) {
      const word = field.dataset.word;
      if (field.value !== field.drawn) {
        setText (entry, word, field.value);
        if (word in entry &&
            RESPONSE_NUMBERS.some (function ([w]) { return w === word; })) {
          entry[word] = number (entry[word]);
        }
      }
    });
  }

  // A row with the form of a response. The row keeps the response, as a card
  // keeps its rule.
  function responseRow (response) {
    const row = element ('div', { className: 'mb-2 config-response' });
    row.base = isObject (response) ? clone (response) : {};
    const actionField = ruleChoice (row.base, 'Action', ACTIONS);
    actionField.addEventListener ('change', function () {
      // Only a dose has a pump and a volume.
      const changed = collectResponse (row);
      if (changed.Action !== 'Dispense') {
        delete changed.Device;
        delete changed.Value;
      }
      row.replaceWith (responseRow (changed));
    });
    row.append (element ('label', { className: 'me-2' }, 'Response ',
      actionField));
    if (row.base.Action === 'Dispense') {
      const devices = formTypes ();
      const pumps = Object.keys (devices).filter (function (key) {
        return devices[key] && devices[key].Dispense;
      });
      row.append (
        element ('label', { className: 'me-2' }, 'Pump ',
          deviceChoice (row.base, pumps)),
        element ('label', { className: 'me-2' }, FIELDS.Value + ' ',
          responseNumber (row.base, 'Value')));
    }
    const removeButton = element ('button', {
      type: 'button', className: 'btn btn-outline-secondary btn-sm',
      textContent: 'Remove'
    });
    removeButton.addEventListener ('click', function () {
      row.remove ();
    });
    row.append (element ('label', { className: 'me-2' }, FIELDS.Delay + ' ',
      responseNumber (row.base, 'Delay')), removeButton);
    return row;
  }

  // The response of a row, from its form and the response it was drawn from.
  function collectResponse (row) {
    const response = clone (row.base);
    takeFields (response, row);
    return response;
  }

  // The value of a rule's limit in the form, or its default. Without either it
  // is empty.
  function limitValue (rule) {
    const card = Array.from (list.children).find (function (card) {
      return card.key === rule.Device;
    });
    const field = card && card.querySelector (
      '[data-measurement="' + CSS.escape (rule.Measurement) + '"] ' +
      '[data-setting="' + CSS.escape (rule.Limit) + '"]'
    );
    return field ? field.value.trim () || field.placeholder : '';
  }

  // What a rule watches, as far as it is chosen.
  function watchText (rule) {
    let text = rule.Device === undefined ? '' : deviceName (rule.Device);
    if (rule.Measurement === undefined) {
      return text;
    }
    text += ', ' + rule.Measurement;
    if (rule.Limit === undefined) {
      return text;
    }
    const value = limitValue (rule);
    if (value === '') {
      return text + ' past a limit that is not set';
    }
    const side = String (rule.Limit).endsWith ('Minimum') ? 'below' : 'above';
    return text + ' ' + side + ' ' + value;
  }

  // Write what each rule watches on its line.
  function describeRules () {
    ruleList.querySelectorAll ('.config-rule').forEach (function (card) {
      card.querySelector ('.config-rule-text').textContent =
        watchText (collectRule (card));
    });
  }

  // A card with a rule's form, which opens when its line is clicked, added to
  // the others. The card keeps the rule, so that what the form doesn't show is
  // kept.
  function addRule (rule, isNew) {
    const card = element ('details', {
      className: 'card mb-2 config-rule', open: isNew
    });
    card.base = isObject (rule) ? clone (rule) : {};
    ruleList.append (card);
    drawRule (card);
  }

  // Draw a card's form from its rule. The number is the one the check's
  // warnings give.
  function drawRule (card) {
    const rule = card.base;
    const number = Array.from (ruleList.children).indexOf (card) + 1;
    const deviceField = deviceChoice (rule, Object.keys (formTypes ()));
    deviceField.addEventListener ('change', function () {
      // The new device may not have the measurement.
      const changed = collectRule (card);
      if (!measurementsOf (changed.Device).includes (changed.Measurement)) {
        delete changed.Measurement;
      }
      card.base = changed;
      drawRule (card);
    });
    const watch = element ('div', { className: 'mb-2 config-watch' },
      element ('label', { className: 'me-2' }, 'Device ', deviceField),
      element ('label', { className: 'me-2' }, 'Measurement ',
        ruleChoice (rule, 'Measurement', measurementsOf (rule.Device).map (
          function (type) { return [type, type]; }))),
      element ('label', { className: 'me-2' }, 'Limit ',
        ruleChoice (rule, 'Limit', MEASUREMENT_SETTINGS.filter (
          function ([word]) { return !TEXT_SETTINGS.includes (word); }))));
    const responses = element ('div', {},
      ...(Array.isArray (rule.Responses) ? rule.Responses : [])
        .map (responseRow));
    const addResponseButton = element ('button', {
      type: 'button', className: 'btn btn-outline-secondary btn-sm me-2',
      textContent: 'Add a response'
    });
    addResponseButton.addEventListener ('click', function () {
      responses.append (responseRow ({}));
    });
    const removeButton = element ('button', {
      type: 'button', className: 'btn btn-outline-danger btn-sm',
      textContent: 'Remove the rule'
    });
    removeButton.addEventListener ('click', function () {
      card.remove ();
      redrawRules ();
    });
    const line = element ('summary', { className: 'card-header' },
      element ('h2', {
        className: 'h5 d-inline me-2', textContent: 'Rule ' + number
      }),
      element ('span', {
        className: 'config-rule-text', textContent: watchText (rule)
      }));
    card.replaceChildren (line, element ('div', { className: 'card-body' },
      watch, responses, addResponseButton, removeButton));
  }

  // The rule of a card, from its form and the rule it was drawn from.
  function collectRule (card) {
    const rule = clone (card.base);
    takeFields (rule, card.querySelector ('.config-watch'));
    const rows = card.querySelectorAll ('.config-response');
    if (rows.length || Array.isArray (rule.Responses)) {
      rule.Responses = Array.from (rows, collectResponse);
    }
    return rule;
  }

  // Draw the rules again, with what was chosen, as their numbers or the
  // devices they may name have changed. If a device's key changed, its old and
  // new ones are given.
  function redrawRules (oldKey, key) {
    ruleList.querySelectorAll ('.config-rule').forEach (function (card) {
      card.base = collectRule (card);
      if (key !== oldKey) {
        [card.base].concat (card.base.Responses || []).forEach (
          function (part) {
            if (part.Device === oldKey) {
              part.Device = key;
            }
          });
      }
      drawRule (card);
    });
  }

  // The rules in the form. Without any, Rules is as config.json has it if it
  // isn't a list: null if there is none.
  function rules () {
    const result = Array.from (ruleList.children, collectRule);
    if (result.length || Array.isArray (savedSettings.Rules)) {
      return result;
    }
    return savedSettings.Rules;
  }

  // A response of a rule in words.
  function responseText (response) {
    if (!isObject (response)) {
      return String (response);
    }
    let action = String (response.Action);
    if (response.Action === 'EmailAdmin') {
      action = 'email the administrator';
    }
    else if (response.Action === 'Dispense') {
      action = 'dose ' + response.Value + ' mL from ' +
        deviceName (response.Device);
    }
    return action + ' (delay ' + response.Delay + ' s)';
  }

  // A rule in words.
  function ruleText (rule) {
    if (!isObject (rule)) {
      return String (rule);
    }
    const responses = Array.isArray (rule.Responses) ? rule.Responses : [];
    return deviceName (rule.Device) + ' ' + rule.Measurement + ' past ' +
      rule.Limit + ': ' +
      (responses.map (responseText).join (', ') || 'no responses');
  }

  // A rule as text to compare: the same whatever the order of its settings.
  function ruleKey (rule) {
    return JSON.stringify (rule, function (key, value) {
      if (isObject (value)) {
        return Object.fromEntries (Object.entries (value).sort ());
      }
      return value;
    });
  }

  // What saving does to the rules. One that was changed is removed as it was,
  // and added as it is now.
  function ruleChanges (sent) {
    const old = (Array.isArray (savedSettings.Rules) ? savedSettings.Rules : [])
      .slice ();
    const added = (Array.isArray (sent) ? sent : []).filter (function (rule) {
      const same = old.findIndex (function (other) {
        return ruleKey (other) === ruleKey (rule);
      });
      if (same >= 0) {
        old.splice (same, 1);
      }
      return same < 0;
    });
    return old.map (function (rule) {
      return 'Saving removes the rule ' + ruleText (rule) + '. ';
    }).concat (added.map (function (rule) {
      return 'Saving adds the rule ' + ruleText (rule) + '. ';
    })).join ('');
  }

  // What saving does, or did, to the devices.
  function changes (check, verbs) {
    const parts = [];
    ['added', 'changed', 'removed'].forEach (function (what, i) {
      if (check[what].length) {
        parts.push (verbs[i] + ' ' +
          check[what].map (deviceName).join (', '));
      }
    });
    return parts.join ('; ');
  }

  function draw () {
    drawSettings ();
    const keys = Object.keys (saved);
    keys.forEach (function (key) {
      setName (key, isObject (saved[key]) ? saved[key].Name : undefined);
    });
    list.replaceChildren (...sortByName (keys).map (function (key) {
      return deviceCard (key, saved[key], false);
    }));
    ruleList.replaceChildren ();
    (Array.isArray (savedSettings.Rules) ? savedSettings.Rules : [])
      .forEach (function (rule) { addRule (rule, false); });
  }

  // List the saved devices in the navigation bar's menu.
  function drawMenu () {
    const menu = document.getElementById ('device-menu');
    const keys = sortByName (Object.keys (saved));
    menu.replaceChildren (...keys.map (function (key) {
      return element ('li', {}, element ('a', {
        className: 'dropdown-item', textContent: deviceName (key),
        href: '/device/' + encodeURIComponent (key)
      }));
    }));
  }

  addButton.addEventListener ('click', function () {
    const type = Object.keys (types).sort ()[0];
    const card = deviceCard (newKey (type), { Type: type }, true);
    list.append (card);
    redrawRules ();
    card.querySelector ('select').focus ();
  });

  addRuleButton.addEventListener ('click', function () {
    addRule ({ Responses: [{}] }, true);
    ruleList.lastElementChild.querySelector ('select').focus ();
  });

  // A device's name or limits may be on the line of a rule.
  page.addEventListener ('change', describeRules);

  saveButton.addEventListener ('click', async function () {
    showProblems (null);
    savedLine.textContent = '';
    saveButton.disabled = true;
    try {
      const sentSettings = settings ();
      const sent = devices ();
      const fields = {
        settings: JSON.stringify (sentSettings), devices: JSON.stringify (sent)
      };
      const check = await sendRequest ('/configure/check', token, fields);
      if (check.warnings.length) {
        showProblems (new Error ('Nothing was saved, as the check found ' +
          'these problems:'), check.warnings);
        return;
      }
      const set = settingChanges (check.settings.filter (function (word) {
        return word !== 'Rules';
      }), sentSettings);
      const effect =
        changes (check, ['starts', 'restarts', 'stops and removes']);
      let question = '';
      if (check.logout) {
        question += check.logout + '. ';
      }
      if (set.length) {
        question += 'Saving sets ' + set.join ('; ') + '. ';
      }
      if (check.settings.includes ('DataFolder')) {
        question += 'Saving moves the data to the new folder. ';
      }
      question += ruleChanges (sentSettings.Rules);
      if (effect) {
        question += 'Saving ' + effect + '.';
      }
      else {
        question += 'Saving starts, restarts, and stops no device.';
      }
      if (!window.confirm (question + ' Save?')) {
        return;
      }
      const done = await sendRequest ('/configure/save', token, fields);
      savedSettings = sentSettings;
      saved = sent;
      Object.keys (saved).forEach (function (key) { usedKeys.add (key); });
      draw ();
      drawMenu ();
      const did = changes (done, ['started', 'restarted', 'stopped']);
      let result = 'Saved.';
      if (done.settings.length) {
        result += ' It set ' + done.settings.map (settingText).join (', ') +
          '.';
      }
      if (did) {
        result += ' It ' + did + '.';
      }
      if (done.settings.includes ('Listen')) {
        result += ' Restart the service to listen on the new addresses.';
      }
      if (check.logout) {
        result += ' You are now logged out.';
      }
      savedLine.textContent = result;
    }
    catch (error) {
      showProblems (error, error.answer && error.answer.warnings);
    }
    finally {
      saveButton.disabled = false;
    }
  });

  draw ();
}) ();
