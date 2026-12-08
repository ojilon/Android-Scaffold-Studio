import JSON5 from 'json5';
import './style.css';

type RuntimeMode = 'java_xml' | 'java_xml_odin_jni' | 'odin_native_activity';

type Widget = {
  type: string;
  id?: string;
  width?: string;
  height?: string;
  margin?: string;
  padding?: string;
  text?: string;
  src?: string;
  onClick?: string;
  navigateTo?: string;
  children?: Widget[];
};

type Screen = {
  id: string;
  states?: string[];
  layout: { type: string; children: Widget[] };
};

type Asset = { kind?: string; source: string; target?: string };

type AppModel = {
  schemaVersion: number;
  app: {
    name: string;
    package: string;
    runtime: RuntimeMode;
    versionCode: number;
    versionName: string;
    minSdk: number;
    targetSdk: number;
    compileSdk: number;
    icon?: string;
    iconSource?: string;
    orientation?: string;
    permissions?: string[];
    assets?: Asset[];
  };
  screens: Screen[];
};

const root = document.querySelector<HTMLDivElement>('#app');
if (!root) throw new Error('The app root element is missing.');

root.innerHTML = `
  <div class="studio-shell">
    <header class="topbar">
      <a class="brand" href="#" aria-label="Android Scaffold Studio home">
        <span class="brand-mark">AS</span>
        <span class="brand-copy"><strong>Scaffold Studio</strong><small>ANDROID · ODIN</small></span>
      </a>
      <div class="topbar-meta"><span class="preview-badge"><i></i> Browser preview</span><span class="divider"></span><span class="local-note">Model-first workspace</span></div>
      <div class="topbar-actions">
        <button class="button button-quiet" id="open-json">{ } <span>JSON</span></button>
        <button class="button button-quiet" id="import-button">↑ <span>Import</span></button>
        <button class="button button-primary" id="export-button">Export model <span>↗</span></button>
        <input type="file" accept=".json,.json5,application/json" id="file-input" hidden />
      </div>
    </header>

    <div class="workspace">
      <aside class="left-rail">
        <div class="project-block">
          <div class="project-avatar">H</div>
          <div class="project-name"><strong id="project-title">Hello</strong><span id="project-package">com.oji.hello</span></div>
          <button class="icon-button" id="sample-button" title="Reload starter model" aria-label="Reload starter model">↻</button>
        </div>
        <div class="rail-section-label">PROJECT</div>
        <button class="rail-link active"><span class="rail-icon">◈</span> App setup <span class="rail-chevron">›</span></button>
        <button class="rail-link" id="screens-nav"><span class="rail-icon">▦</span> Screens <span class="count-pill" id="screen-count">1</span></button>
        <button class="rail-link" id="assets-nav"><span class="rail-icon">▧</span> Assets <span class="count-pill" id="asset-count">0</span></button>
        <div class="rail-section-label rail-label-row"><span>SCREENS</span><button class="tiny-add" id="add-screen" title="Add screen">+</button></div>
        <div class="screen-list" id="screen-list"></div>
        <div class="rail-spacer"></div>
        <div class="pipeline-card">
          <div class="pipeline-icon">⌘</div>
          <strong>CLI is the contract</strong>
          <p>Generate and build with the Odin CLI. This browser scaffold edits JSON and previews layouts only.</p>
          <a href="https://github.com/ojilon/Android-Scaffold-Studio" target="_blank" rel="noreferrer">Project notes <span>↗</span></a>
        </div>
      </aside>

      <main class="main-stage">
        <div class="stage-heading">
          <div><div class="eyebrow">WORKSPACE / APP SETUP</div><h1 id="heading-name">Hello</h1><p>Describe the app once. Scaffold Studio keeps your model, generated Android structure, and handwritten logic separate.</p></div>
          <div class="stage-actions"><span class="runtime-chip" id="runtime-chip">JAVA + XML</span><button class="button button-outline" id="copy-command">Copy CLI command</button></div>
        </div>

        <div class="editor-grid">
          <section class="phone-column">
            <div class="preview-toolbar">
              <div class="toolbar-title"><span class="live-dot"></span><strong>Live preview</strong><span class="preview-mode">MODEL RENDER</span></div>
              <div class="preview-controls"><label class="mini-select-wrap"><span>Screen</span><select id="screen-select" aria-label="Preview screen"></select></label><label class="mini-select-wrap"><span>State</span><select id="state-select" aria-label="Preview state"></select></label></div>
            </div>
            <div class="phone-canvas">
              <div class="canvas-hint"><span>↗</span> Interactive model preview <span class="canvas-hint-separator">·</span> 360 × 780</div>
              <div class="phone-frame">
                <div class="phone-hardware"><span></span><i></i></div>
                <div class="phone-screen">
                  <div class="device-status"><span>9:41</span><span class="status-icons">● ▮ ▰</span></div>
                  <div class="device-appbar"><button class="device-back" aria-label="Back">‹</button><strong id="device-title">Hello</strong><span class="device-menu">⋮</span></div>
                  <div class="device-content" id="preview-content"></div>
                  <div class="device-navigation"><span></span></div>
                </div>
              </div>
              <div class="canvas-foot"><span class="green-status"></span> Layout from model.json <span class="foot-spacer"></span><span id="preview-screen-label">home · content</span></div>
            </div>
            <div class="command-panel">
              <div class="command-header"><div><span class="eyebrow">NEXT STEP</span><strong>Build this project locally</strong></div><span class="terminal-mark">›_</span></div>
              <div class="command-line"><code id="command-text">asstudio build ./hello-app</code><button id="command-copy" class="copy-small" title="Copy command">⧉</button></div>
              <div class="command-note"><span>●</span> Gradle, Odin, SDK/NDK, and adb run on your machine — not in this preview.</div>
            </div>
          </section>

          <aside class="inspector-column">
            <div class="inspector-tabs"><button class="inspector-tab active">Properties</button><button class="inspector-tab" id="json-tab">Model JSON</button></div>
            <div class="inspector-scroll">
              <section class="inspector-section">
                <div class="section-heading"><div><span class="eyebrow">APP IDENTITY</span><h2>App setup</h2></div><span class="section-icon">◈</span></div>
                <label class="field-label" for="field-name">Display name</label><input class="text-field" id="field-name" autocomplete="off" />
                <label class="field-label" for="field-package">Application ID</label><input class="text-field mono-field" id="field-package" autocomplete="off" />
                <div class="field-pair"><div><label class="field-label" for="field-version">Version name</label><input class="text-field" id="field-version" /></div><div><label class="field-label" for="field-version-code">Version code</label><input class="text-field" id="field-version-code" type="number" min="1" /></div></div>
                <label class="field-label" for="field-runtime">App approach</label><select class="text-field select-field" id="field-runtime">
                  <option value="java_xml">Java + XML</option>
                  <option value="java_xml_odin_jni">Java + XML + Odin (JNI)</option>
                  <option value="odin_native_activity">Odin NativeActivity</option>
                </select>
                <div class="field-pair sdk-pair"><div><label class="field-label" for="field-min-sdk">Minimum SDK</label><input class="text-field" id="field-min-sdk" type="number" min="21" /></div><div><label class="field-label" for="field-target-sdk">Target SDK</label><input class="text-field" id="field-target-sdk" type="number" min="21" /></div></div>
                <div class="field-help" id="sdk-help">Starter defaults: minSdk 26, targetSdk 34, compileSdk 36. Odin Android targets require API 29 or newer.</div>
              </section>

              <section class="inspector-section screen-inspector">
                <div class="section-heading"><div><span class="eyebrow">SCREEN TREE</span><h2 id="selected-screen-title">home</h2></div><span class="component-count" id="widget-count">0 widgets</span></div>
                <div class="widget-tree" id="widget-tree"></div>
              </section>

              <section class="inspector-section widget-inspector">
                <div class="section-heading"><div><span class="eyebrow">SELECTION</span><h2 id="widget-heading">Widget properties</h2></div><span class="section-icon">⌗</span></div>
                <label class="field-label" for="widget-id">Resource ID</label><input class="text-field mono-field" id="widget-id" placeholder="select a widget" />
                <label class="field-label" for="widget-text">Text / hint</label><input class="text-field" id="widget-text" placeholder="—" />
                <div class="field-pair"><div><label class="field-label" for="widget-onclick">onClick handler</label><input class="text-field mono-field" id="widget-onclick" placeholder="retry" /></div><div><label class="field-label" for="widget-nav">Navigate to</label><input class="text-field mono-field" id="widget-nav" placeholder="screen id" /></div></div>
                <div class="field-help">Handler code belongs in the user-owned Activity or Odin logic file, not in generated screen bases.</div>
              </section>

              <section class="inspector-section assets-inspector">
                <div class="section-heading"><div><span class="eyebrow">RESOURCES</span><h2>Assets & icon</h2></div><span class="section-icon">▧</span></div>
                <div class="asset-summary" id="asset-summary"></div>
                <div class="field-help">Paths in app.assets are relative to the model file. The CLI copies them into Android asset/resource folders.</div>
              </section>
            </div>
            <div class="inspector-footer"><span class="save-indicator"></span><span id="save-status">Local preview · edits not sent to a backend</span><button id="apply-json" class="button button-primary button-small" hidden>Apply JSON</button></div>
          </aside>
        </div>

        <section class="json-drawer" id="json-drawer" hidden>
          <div class="drawer-head"><div><span class="eyebrow">FALLBACK WORKFLOW</span><h2>Model JSON</h2><p>Import, edit, or export the same JSON model used by the CLI.</p></div><button class="icon-button" id="close-json" aria-label="Close JSON editor">×</button></div>
          <textarea id="json-editor" spellcheck="false" aria-label="App model JSON"></textarea>
          <div class="drawer-foot"><span id="json-message">Import accepts JSON5 comments and trailing commas; export is standard JSON.</span><button class="button button-primary" id="apply-json-drawer">Apply model</button></div>
        </section>
      </main>
    </div>
    <footer class="statusbar"><div><span class="green-status"></span><strong>Preview only</strong><span>·</span><span>Browser editor scaffold, not an Android build service</span></div><div class="status-links"><span>CLI contract: <code>asstudio</code></span><span class="divider"></span><span>Future: Odin-owned window/UI</span></div></footer>
    <div class="toast" id="toast" role="status" aria-live="polite"></div>
  </div>
`;

const $ = <T extends HTMLElement>(selector: string) => {
  const element = root!.querySelector<T>(selector);
  if (!element) throw new Error(`Missing UI element: ${selector}`);
  return element;
};

let model: AppModel = {
  schemaVersion: 1,
  app: { name: 'Hello', package: 'com.oji.hello', runtime: 'java_xml', versionCode: 1, versionName: '1.0', minSdk: 26, targetSdk: 34, compileSdk: 36, assets: [] },
  screens: [{ id: 'home', states: ['loading', 'content', 'error'], layout: { type: 'column', children: [{ type: 'text', id: 'title', text: 'Hello' }, { type: 'button', id: 'retry', text: 'Retry', onClick: 'retry' }] } }],
};
let selectedScreenId = 'home';
let selectedState = 'content';
let selectedWidgetPath: number[] | null = null;
let toastTimer = 0;

const runtimeNames: Record<RuntimeMode, string> = {
  java_xml: 'JAVA + XML',
  java_xml_odin_jni: 'JAVA + XML + ODIN JNI',
  odin_native_activity: 'ODIN NATIVEACTIVITY',
};

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function readModelString(record: Record<string, unknown>, key: string, fallback: string, path: string): string {
  const value = record[key];
  if (value === undefined) return fallback;
  if (typeof value !== 'string') throw new Error(`${path}.${key} must be a string.`);
  return value;
}

function readOptionalModelString(record: Record<string, unknown>, key: string, path: string): string | undefined {
  const value = record[key];
  if (value === undefined) return undefined;
  if (typeof value !== 'string') throw new Error(`${path}.${key} must be a string.`);
  return value;
}

function readModelInteger(record: Record<string, unknown>, key: string, fallback: number, path: string): number {
  const value = record[key];
  if (value === undefined) return fallback;
  if (typeof value !== 'number' || !Number.isInteger(value)) throw new Error(`${path}.${key} must be an integer.`);
  return value;
}

function readModelStringArray(value: unknown, fallback: string[], path: string): string[] {
  if (value === undefined) return fallback;
  if (!Array.isArray(value)) throw new Error(`${path} must be an array of strings.`);
  return value.map((item, index) => {
    if (typeof item !== 'string') throw new Error(`${path}[${index}] must be a string.`);
    return item;
  });
}

function normalizeWidget(value: unknown, path: string): Widget {
  if (!isRecord(value)) throw new Error(`${path} must be a widget object.`);
  if (typeof value.type !== 'string' || value.type.length === 0) throw new Error(`${path}.type must be a non-empty string.`);
  const stringFields = ['id', 'width', 'height', 'margin', 'padding', 'text', 'src', 'onClick', 'navigateTo'];
  for (const field of stringFields) {
    if (value[field] !== undefined && typeof value[field] !== 'string') {
      throw new Error(`${path}.${field} must be a string.`);
    }
  }
  if (value.children !== undefined && !Array.isArray(value.children)) {
    throw new Error(`${path}.children must be an array.`);
  }
  const widget = { ...value, type: value.type } as Widget;
  if (Array.isArray(value.children)) {
    widget.children = value.children.map((child, index) => normalizeWidget(child, `${path}.children[${index}]`));
  }
  return widget;
}

function normalizeAssets(value: unknown): Asset[] {
  if (value === undefined) return [];
  if (!Array.isArray(value)) throw new Error('app.assets must be an array.');
  return value.map((item, index) => {
    const path = `app.assets[${index}]`;
    if (!isRecord(item)) throw new Error(`${path} must be an asset object.`);
    if (typeof item.source !== 'string') throw new Error(`${path}.source must be a string.`);
    if (item.kind !== undefined && typeof item.kind !== 'string') throw new Error(`${path}.kind must be a string.`);
    if (item.target !== undefined && typeof item.target !== 'string') throw new Error(`${path}.target must be a string.`);
    return { ...item, source: item.source } as Asset;
  });
}

function normalizeModel(value: unknown): AppModel {
  if (!isRecord(value)) throw new Error('Model root must be an object.');
  if (!isRecord(value.app)) throw new Error('Model must contain an app object.');
  if (!Array.isArray(value.screens)) throw new Error('Model screens must be an array.');

  const schemaVersion = value.schemaVersion ?? 1;
  if (typeof schemaVersion !== 'number' || !Number.isInteger(schemaVersion)) {
    throw new Error('schemaVersion must be an integer.');
  }
  const app = value.app;
  const appPath = 'app';
  const runtimeValue = readModelString(app, 'runtime', 'java_xml', appPath);
  if (!Object.hasOwn(runtimeNames, runtimeValue)) throw new Error(`Unsupported runtime: ${runtimeValue}`);
  const defaultMinSdk = runtimeValue === 'java_xml' ? 26 : 29;

  const screens = value.screens.map((item, index): Screen => {
    const path = `screens[${index}]`;
    if (!isRecord(item)) throw new Error(`${path} must be a screen object.`);
    const rawLayout = item.layout;
    if (rawLayout !== undefined && !isRecord(rawLayout)) throw new Error(`${path}.layout must be an object.`);
    const layout = isRecord(rawLayout) ? rawLayout : {};
    const layoutType = readModelString(layout, 'type', 'column', `${path}.layout`);
    const children = layout.children === undefined ? [] : layout.children;
    if (!Array.isArray(children)) throw new Error(`${path}.layout.children must be an array.`);
    const states = readModelStringArray(item.states, ['content'], `${path}.states`);
    const id = readModelString(item, 'id', `screen_${index + 1}`, path);
    return {
      ...item,
      id,
      states,
      layout: {
        ...layout,
        type: layoutType,
        children: children.map((child, childIndex) => normalizeWidget(child, `${path}.layout.children[${childIndex}]`)),
      },
    };
  });

  return {
    ...value,
    schemaVersion,
    app: {
      ...app,
      name: readModelString(app, 'name', 'Untitled app', appPath),
      package: readModelString(app, 'package', 'com.example.app', appPath),
      runtime: runtimeValue as RuntimeMode,
      versionCode: readModelInteger(app, 'versionCode', 1, appPath),
      versionName: readModelString(app, 'versionName', '1.0', appPath),
      minSdk: readModelInteger(app, 'minSdk', defaultMinSdk, appPath),
      targetSdk: readModelInteger(app, 'targetSdk', 34, appPath),
      compileSdk: readModelInteger(app, 'compileSdk', 36, appPath),
      icon: readOptionalModelString(app, 'icon', appPath),
      iconSource: readOptionalModelString(app, 'iconSource', appPath),
      orientation: readModelString(app, 'orientation', 'unspecified', appPath),
      permissions: readModelStringArray(app.permissions, [], 'app.permissions'),
      assets: normalizeAssets(app.assets),
    },
    screens,
  };
}

function activeScreen(): Screen | undefined {
  return model.screens.find((screen) => screen.id === selectedScreenId) ?? model.screens[0];
}

function widgetAt(path: number[]): Widget | undefined {
  const screen = activeScreen();
  if (!screen || path.length === 0) return undefined;
  let list = screen.layout.children;
  let widget: Widget | undefined;
  for (const index of path) {
    widget = list[index];
    if (!widget) return undefined;
    list = widget.children ?? [];
  }
  return widget;
}

function setInput(selector: string, value: string | number): void {
  ($(selector) as HTMLInputElement | HTMLSelectElement).value = String(value);
}

function bindAppInput(selector: string, key: keyof AppModel['app'], numeric = false): void {
  const input = $(selector) as HTMLInputElement | HTMLSelectElement;
  input.addEventListener('change', () => {
    const value = numeric ? Number(input.value) : input.value;
    (model.app as unknown as Record<string, string | number | undefined>)[key] = value;
    if (key === 'runtime' && value !== 'java_xml' && model.app.minSdk < 29) model.app.minSdk = 29;
    render();
  });
}

function createTreeItem(widget: Widget, path: number[], depth: number): HTMLElement {
  const button = document.createElement('button');
  button.className = 'tree-item';
  button.style.setProperty('--depth', String(depth));
  button.classList.toggle('selected', JSON.stringify(selectedWidgetPath) === JSON.stringify(path));
  button.dataset.path = JSON.stringify(path);
  const typeMark = document.createElement('span');
  typeMark.className = `tree-mark mark-${widget.type}`;
  typeMark.textContent = widget.type === 'button' ? '▰' : widget.type === 'text' ? 'T' : widget.type === 'image' ? '▧' : '◫';
  const title = document.createElement('span');
  title.className = 'tree-title';
  title.textContent = widget.id || widget.type;
  const type = document.createElement('span');
  type.className = 'tree-type';
  type.textContent = widget.type;
  button.append(typeMark, title, type);
  button.addEventListener('click', () => {
    selectedWidgetPath = path;
    render();
  });
  const wrapper = document.createElement('div');
  wrapper.className = 'tree-node';
  wrapper.append(button);
  (widget.children ?? []).forEach((child, index) => wrapper.append(createTreeItem(child, [...path, index], depth + 1)));
  return wrapper;
}

function renderScreenSelectors(): void {
  const screenSelect = $('#screen-select') as HTMLSelectElement;
  const screenList = $('#screen-list');
  screenSelect.replaceChildren();
  screenList.replaceChildren();
  model.screens.forEach((screen) => {
    const option = document.createElement('option');
    option.value = screen.id;
    option.textContent = screen.id;
    screenSelect.append(option);

    const item = document.createElement('button');
    item.className = 'screen-item';
    item.classList.toggle('selected', screen.id === selectedScreenId);
    item.innerHTML = '<span class="screen-glyph">▦</span><span class="screen-item-name"></span><span class="screen-live"></span>';
    item.querySelector('.screen-item-name')!.textContent = screen.id;
    item.addEventListener('click', () => {
      selectedScreenId = screen.id;
      selectedWidgetPath = null;
      render();
    });
    screenList.append(item);
  });
  if (model.screens.length === 0) {
    const empty = document.createElement('div');
    empty.className = 'empty-rail';
    empty.textContent = 'No XML screens in NativeActivity mode';
    screenList.append(empty);
  }
  if (activeScreen()) screenSelect.value = activeScreen()!.id;
  $('#screen-count').textContent = String(model.screens.length);
  $('#asset-count').textContent = String(model.app.assets?.length ?? 0);
}

function renderTree(): void {
  const tree = $('#widget-tree');
  tree.replaceChildren();
  const screen = activeScreen();
  const count = screen ? countWidgets(screen.layout.children) : 0;
  $('#widget-count').textContent = `${count} widget${count === 1 ? '' : 's'}`;
  $('#selected-screen-title').textContent = screen?.id ?? 'NativeActivity';
  if (!screen) {
    const empty = document.createElement('div');
    empty.className = 'empty-state';
    empty.textContent = 'NativeActivity mode owns its view through the Android native window. Switch app approach or add screens to use XML.';
    tree.append(empty);
    return;
  }
  screen.layout.children.forEach((widget, index) => tree.append(createTreeItem(widget, [index], 0)));
  if (screen.layout.children.length === 0) {
    const empty = document.createElement('div');
    empty.className = 'empty-state';
    empty.textContent = 'This screen has no widgets yet.';
    tree.append(empty);
  }
}

function countWidgets(widgets: Widget[]): number {
  return widgets.reduce((count, widget) => count + 1 + countWidgets(widget.children ?? []), 0);
}

function renderWidgetPreview(widget: Widget, path: number[]): HTMLElement {
  const element = document.createElement(widget.type === 'button' ? 'button' : widget.type === 'input' ? 'input' : 'div');
  element.className = `preview-widget preview-${widget.type}`;
  element.dataset.path = JSON.stringify(path);
  if (JSON.stringify(selectedWidgetPath) === JSON.stringify(path)) element.classList.add('is-selected');
  if (widget.id) element.dataset.widgetId = widget.id;
  if (widget.type === 'column' || widget.type === 'row') {
    element.classList.add(widget.type === 'row' ? 'preview-row' : 'preview-column');
    (widget.children ?? []).forEach((child, index) => element.append(renderWidgetPreview(child, [...path, index])));
  } else if (widget.type === 'text') {
    element.textContent = widget.text || 'Text';
  } else if (widget.type === 'button') {
    element.textContent = widget.text || 'Button';
  } else if (widget.type === 'input') {
    (element as HTMLInputElement).placeholder = widget.text || 'Enter text';
    (element as HTMLInputElement).value = '';
  } else if (widget.type === 'image') {
    element.textContent = widget.src ? `▧  ${widget.src}` : '▧  Image';
  } else if (widget.type === 'spacer') {
    element.setAttribute('aria-label', 'Spacer');
  } else {
    element.textContent = widget.text || widget.type;
  }
  element.addEventListener('click', (event) => {
    event.stopPropagation();
    if (widget.navigateTo && model.screens.some((screen) => screen.id === widget.navigateTo)) {
      selectedScreenId = widget.navigateTo;
      selectedWidgetPath = null;
    } else {
      selectedWidgetPath = path;
    }
    render();
    if (widget.onClick) toast(`Handler “${widget.onClick}” is authored in the project logic.`);
  });
  return element;
}

function renderPreview(): void {
  const content = $('#preview-content');
  content.replaceChildren();
  const screen = activeScreen();
  const appName = model.app.name || 'Untitled app';
  $('#device-title').textContent = appName;
  $('#preview-screen-label').textContent = `${screen?.id ?? 'native'} · ${selectedState}`;
  if (!screen) {
    const native = document.createElement('div');
    native.className = 'native-preview';
    native.innerHTML = '<span>ODIN</span><strong>NativeActivity</strong><small>Native window preview is scaffold-only</small>';
    content.append(native);
    return;
  }
  if (selectedState === 'loading') {
    const loading = document.createElement('div');
    loading.className = 'state-message';
    loading.innerHTML = '<span class="spinner"></span><strong>Loading…</strong><small>Model state: loading</small>';
    content.append(loading);
    return;
  }
  if (selectedState === 'error') {
    const error = document.createElement('div');
    error.className = 'state-message error-state';
    error.innerHTML = '<span class="error-symbol">!</span><strong>Something went wrong</strong><button class="preview-widget preview-button">Retry</button><small>Model state: error</small>';
    content.append(error);
    return;
  }
  const layout = document.createElement('div');
  layout.className = `preview-root ${screen.layout.type === 'row' ? 'preview-row' : 'preview-column'}`;
  screen.layout.children.forEach((widget, index) => layout.append(renderWidgetPreview(widget, [index])));
  content.append(layout);
}

function renderStateSelector(): void {
  const stateSelect = $('#state-select') as HTMLSelectElement;
  const states = activeScreen()?.states?.length ? activeScreen()!.states! : ['content'];
  stateSelect.replaceChildren();
  states.forEach((state) => {
    const option = document.createElement('option');
    option.value = state;
    option.textContent = state[0].toUpperCase() + state.slice(1);
    stateSelect.append(option);
  });
  if (!states.includes(selectedState)) selectedState = states.includes('content') ? 'content' : states[0];
  stateSelect.value = selectedState;
}

function renderInspector(): void {
  setInput('#field-name', model.app.name);
  setInput('#field-package', model.app.package);
  setInput('#field-version', model.app.versionName);
  setInput('#field-version-code', model.app.versionCode);
  setInput('#field-runtime', model.app.runtime);
  setInput('#field-min-sdk', model.app.minSdk);
  setInput('#field-target-sdk', model.app.targetSdk);
  const minSdkInput = $('#field-min-sdk') as HTMLInputElement;
  minSdkInput.min = model.app.runtime === 'java_xml' ? '21' : '29';
  $('#sdk-help').textContent = model.app.runtime === 'java_xml'
    ? 'Starter defaults: minSdk 26, targetSdk 34, compileSdk 36.'
    : 'Odin Android requires minSdk 29 or newer. NativeActivity’s Odin bundler uses the newest installed platform; choose Gradle to honor the model SDK values.';
  const widget = selectedWidgetPath ? widgetAt(selectedWidgetPath) : undefined;
  const id = $('#widget-id') as HTMLInputElement;
  const text = $('#widget-text') as HTMLInputElement;
  const click = $('#widget-onclick') as HTMLInputElement;
  const nav = $('#widget-nav') as HTMLInputElement;
  const enabled = !!widget;
  [id, text, click, nav].forEach((input) => { input.disabled = !enabled; });
  id.value = widget?.id ?? '';
  text.value = widget?.text ?? '';
  click.value = widget?.onClick ?? '';
  nav.value = widget?.navigateTo ?? '';
  $('#widget-heading').textContent = widget ? `${widget.type} widget` : 'Widget properties';
  renderAssets();
  $('#project-title').textContent = model.app.name || 'Untitled app';
  $('#project-package').textContent = model.app.package || 'com.example.app';
  $('#heading-name').textContent = model.app.name || 'Untitled app';
  $('#runtime-chip').textContent = runtimeNames[model.app.runtime];
}

function renderAssets(): void {
  const summary = $('#asset-summary');
  summary.replaceChildren();
  const assets = [...(model.app.assets ?? [])];
  if (model.app.iconSource) assets.unshift({ kind: 'icon', source: model.app.iconSource });
  if (model.app.icon && !model.app.iconSource) assets.unshift({ kind: 'icon reference', source: model.app.icon });
  if (assets.length === 0) {
    const empty = document.createElement('div');
    empty.className = 'asset-row empty-asset';
    empty.textContent = 'No assets declared in this model.';
    summary.append(empty);
    return;
  }
  assets.forEach((asset) => {
    const row = document.createElement('div');
    row.className = 'asset-row';
    const icon = document.createElement('span');
    icon.className = 'asset-kind-icon';
    icon.textContent = asset.kind === 'icon' ? '✦' : '▧';
    const details = document.createElement('span');
    details.className = 'asset-details';
    const name = document.createElement('strong');
    name.textContent = asset.kind ?? 'asset';
    const path = document.createElement('small');
    path.textContent = asset.source;
    details.append(name, path);
    row.append(icon, details);
    summary.append(row);
  });
}

function render(): void {
  if (!model.screens.some((screen) => screen.id === selectedScreenId)) selectedScreenId = model.screens[0]?.id ?? '';
  renderScreenSelectors();
  renderStateSelector();
  renderTree();
  renderInspector();
  renderPreview();
  updateCommands();
  $('#save-status').textContent = 'Local preview · edits not sent to a backend';
}

function updateCommands(): void {
  const projectName = (model.app.name || 'my-app').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '') || 'my-app';
  $('#command-text').textContent = `asstudio build ./${projectName}`;
}

function writeWidgetField(field: 'id' | 'text' | 'onClick' | 'navigateTo', value: string): void {
  const widget = selectedWidgetPath ? widgetAt(selectedWidgetPath) : undefined;
  if (!widget) return;
  if (value === '' && field !== 'text') delete widget[field];
  else widget[field] = value;
  render();
}

function showJsonDrawer(show: boolean): void {
  const drawer = $('#json-drawer');
  drawer.hidden = !show;
  const editor = $('#json-editor') as HTMLTextAreaElement;
  const apply = $('#apply-json') as HTMLButtonElement;
  apply.hidden = !show;
  if (show) editor.value = JSON.stringify(model, null, 2);
}

function applyJson(): void {
  const editor = $('#json-editor') as HTMLTextAreaElement;
  try {
    model = normalizeModel(JSON5.parse(editor.value));
    selectedScreenId = model.screens[0]?.id ?? '';
    selectedWidgetPath = null;
    $('#json-message').textContent = 'Model loaded into the preview.';
    toast('Model applied to the preview.');
    render();
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    $('#json-message').textContent = `Could not apply model: ${message}`;
    toast('JSON parse or shape error. Check the editor message.');
  }
}

function exportModel(): void {
  const blob = new Blob([JSON.stringify(model, null, 2) + '\n'], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = 'model.json';
  anchor.click();
  URL.revokeObjectURL(url);
  toast('Downloaded model.json');
}

function toast(message: string): void {
  const node = $('#toast');
  node.textContent = message;
  node.classList.add('visible');
  window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(() => node.classList.remove('visible'), 2600);
}

function copyCommand(): void {
  const command = $('#command-text').textContent ?? 'asstudio build .';
  if (!navigator.clipboard?.writeText) {
    toast(`Copy this command manually: ${command}`);
    return;
  }
  void navigator.clipboard.writeText(command)
    .then(() => toast('CLI build command copied.'))
    .catch(() => toast(`Copy this command manually: ${command}`));
}

$('#screen-select').addEventListener('change', (event) => {
  selectedScreenId = (event.currentTarget as HTMLSelectElement).value;
  selectedWidgetPath = null;
  render();
});
$('#state-select').addEventListener('change', (event) => {
  selectedState = (event.currentTarget as HTMLSelectElement).value;
  renderPreview();
  $('#preview-screen-label').textContent = `${activeScreen()?.id ?? 'native'} · ${selectedState}`;
});

bindAppInput('#field-name', 'name');
bindAppInput('#field-package', 'package');
bindAppInput('#field-version', 'versionName');
bindAppInput('#field-version-code', 'versionCode', true);
bindAppInput('#field-runtime', 'runtime');
bindAppInput('#field-min-sdk', 'minSdk', true);
bindAppInput('#field-target-sdk', 'targetSdk', true);

$('#widget-id').addEventListener('change', (event) => writeWidgetField('id', (event.currentTarget as HTMLInputElement).value));
$('#widget-text').addEventListener('change', (event) => writeWidgetField('text', (event.currentTarget as HTMLInputElement).value));
$('#widget-onclick').addEventListener('change', (event) => writeWidgetField('onClick', (event.currentTarget as HTMLInputElement).value));
$('#widget-nav').addEventListener('change', (event) => writeWidgetField('navigateTo', (event.currentTarget as HTMLInputElement).value));

$('#add-screen').addEventListener('click', () => {
  const id = `screen_${model.screens.length + 1}`;
  model.screens.push({ id, states: ['content'], layout: { type: 'column', children: [{ type: 'text', id: `${id}_title`, text: 'New screen' }] } });
  selectedScreenId = id;
  selectedState = 'content';
  render();
  toast(`Added screen “${id}”.`);
});
$('#screens-nav').addEventListener('click', () => $('#screen-select').focus());
$('#assets-nav').addEventListener('click', () => $('.assets-inspector').scrollIntoView({ behavior: 'smooth', block: 'center' }));
$('#open-json').addEventListener('click', () => showJsonDrawer(true));
$('#json-tab').addEventListener('click', () => showJsonDrawer(true));
$('#close-json').addEventListener('click', () => showJsonDrawer(false));
$('#apply-json').addEventListener('click', applyJson);
$('#apply-json-drawer').addEventListener('click', applyJson);
$('#export-button').addEventListener('click', exportModel);
$('#import-button').addEventListener('click', () => ($('#file-input') as HTMLInputElement).click());
$('#file-input').addEventListener('change', async (event) => {
  const file = (event.currentTarget as HTMLInputElement).files?.[0];
  if (!file) return;
  try {
    model = normalizeModel(JSON5.parse(await file.text()));
    selectedScreenId = model.screens[0]?.id ?? '';
    selectedWidgetPath = null;
    render();
    toast(`Imported ${file.name}`);
  } catch (error) {
    toast(error instanceof Error ? error.message : 'Unable to read JSON model.');
  }
});
$('#sample-button').addEventListener('click', async () => {
  await loadSample();
  toast('Starter model reloaded.');
});
$('#copy-command').addEventListener('click', copyCommand);
$('#command-copy').addEventListener('click', copyCommand);

async function loadSample(): Promise<void> {
  try {
    const response = await fetch('/hello.json');
    if (!response.ok) throw new Error('Starter model not found.');
    model = normalizeModel(await response.json());
  } catch {
    // Keep a useful offline fallback if the static sample cannot be fetched.
    model = normalizeModel({
      schemaVersion: 1,
      app: { name: 'Hello', package: 'com.oji.hello', runtime: 'java_xml', minSdk: 26, targetSdk: 34, compileSdk: 36 },
      screens: [{ id: 'home', states: ['loading', 'content', 'error'], layout: { type: 'column', children: [{ type: 'text', id: 'title', text: 'Hello' }, { type: 'button', id: 'retry', text: 'Retry', onClick: 'retry' }] } }],
    });
  }
  selectedScreenId = model.screens[0]?.id ?? '';
  selectedState = 'content';
  selectedWidgetPath = null;
  render();
}

void loadSample();
