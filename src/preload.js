const { contextBridge, ipcRenderer, webUtils } = require('electron');
const CH = ['state', 'system', 'media', 'clips', 'slide', 'close', 'info', 'supa'];
contextBridge.exposeInMainWorld('app', {
  call: (name, ...a) => ipcRenderer.invoke('call', name, ...a),
  set: (keys, value) => ipcRenderer.send('set', keys, value),
  on: (ch, f) => { if (CH.includes(ch)) ipcRenderer.on(ch, (_, v) => f(v)); },
  size: s => ipcRenderer.send('size', s),
  pop: open => ipcRenderer.invoke('pop', open),
  drag: p => ipcRenderer.send('drag', p),
  pathFor: f => webUtils.getPathForFile(f)
});
