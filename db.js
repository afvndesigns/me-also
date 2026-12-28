/* Lightweight IndexedDB store shared between Admin (/admin/) and Visitor (index.html)
 * Stores full-resolution poster frames without hitting the 5MB localStorage limit.
 */
(function (global) {
  const DB_NAME = 'df_poster_studio_v1';
  const DB_VERSION = 1;
  const STORE = 'campaigns';

  function openDB() {
    return new Promise((resolve, reject) => {
      if (!('indexedDB' in global)) {
        reject(new Error('IndexedDB unavailable'));
        return;
      }
      const req = indexedDB.open(DB_NAME, DB_VERSION);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains(STORE)) {
          db.createObjectStore(STORE, { keyPath: 'id' });
        }
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error || new Error('Failed to open IndexedDB'));
    });
  }

  async function withStore(mode, fn) {
    const db = await openDB();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE, mode);
      const store = tx.objectStore(STORE);
      const res = fn(store);
      tx.oncomplete = () => { db.close(); resolve(res && res.result !== undefined ? res.result : res); };
      tx.onerror = () => { db.close(); reject(tx.error); };
    });
  }

  global.PosterStore = {
    async list() {
      try {
        const items = await withStore('readonly', s => s.getAll());
        return Array.isArray(items)
          ? items.sort((a, b) => (b.updatedAt || 0) - (a.updatedAt || 0))
          : [];
      } catch { return []; }
    },
    async get(id) {
      try {
        return await withStore('readonly', s => s.get(id));
      } catch { return null; }
    },
    async save(campaign) {
      const record = { ...campaign, updatedAt: Date.now() };
      await withStore('readwrite', s => s.put(record));
      return record;
    },
    async remove(id) {
      await withStore('readwrite', s => s.delete(id));
    }
  };
})(window);
