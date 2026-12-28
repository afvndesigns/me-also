/* Supabase Auth, RBAC, Events CRUD, Storage & Analytics client wrapper.
 * Automatically activates only when config.js contains valid url + anonKey.
 */
(function (global) {
  const cfg = global.APP_SUPABASE_CONFIG || {};
  const isConfigured = Boolean(
    cfg.url && cfg.anonKey && /^https:\/\//i.test(cfg.url) && cfg.anonKey.length > 20
  );

  let client = null;
  function getClient() {
    if (!isConfigured) return null;
    if (!client && global.supabase && typeof global.supabase.createClient === 'function') {
      client = global.supabase.createClient(cfg.url, cfg.anonKey, {
        auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
      });
    }
    return client;
  }

  function mapRowToCampaign(row) {
    if (!row) return null;
    const stats = Array.isArray(row.event_stats) ? row.event_stats[0] : row.event_stats;
    return {
      id: row.id,
      slug: row.slug,
      status: row.status || 'draft',
      createdBy: row.created_by,
      brandTitle: row.brand_title,
      dateBadge: row.date_badge || '',
      brandSub: row.brand_sub || '',
      themeAccent: row.theme_accent || '#f5ce24',
      shareCaption: row.share_caption || '',
      filePrefix: row.file_prefix || row.slug,
      frameDataUrl: null,
      frameSources: row.frame_url ? [row.frame_url] : [],
      frameUrl: row.frame_url || '',
      frameStoragePath: row.frame_storage_path || '',
      width: row.width || 1440,
      height: row.height || 2560,
      slot: row.slot || { x: 679, y: 875, w: 472, h: 646, shape: 'rect', radius: 0 },
      text: row.text_config || {},
      permissions: row.permissions || {},
      stats: stats || { generated_count: 0, downloaded_count: 0, shared_count: 0 },
      updatedAt: row.updated_at ? new Date(row.updated_at).getTime() : Date.now(),
      isCloud: true
    };
  }

  global.PosterCloud = {
    isConfigured,
    getClient,

    async getSession() {
      const sb = getClient(); if (!sb) return null;
      const { data } = await sb.auth.getSession();
      return data?.session || null;
    },

    onAuthStateChange(cb) {
      const sb = getClient(); if (!sb) return { data: { subscription: { unsubscribe() {} } } };
      return sb.auth.onAuthStateChange(cb);
    },

    async getProfile(userId) {
      const sb = getClient(); if (!sb || !userId) return null;
      const { data, error } = await sb.from('profiles').select('id,email,full_name,role,created_at').eq('id', userId).single();
      if (error) return null;
      return data;
    },

    async signIn(email, password) {
      const sb = getClient();
      const { data, error } = await sb.auth.signInWithPassword({ email, password });
      if (error) throw error;
      return data;
    },

    async signUp(email, password, fullName) {
      const sb = getClient();
      const { data, error } = await sb.auth.signUp({
        email,
        password,
        options: { data: { full_name: fullName || '' }, emailRedirectTo: location.href.split('?')[0] }
      });
      if (error) throw error;
      return data;
    },

    async resetPassword(email) {
      const sb = getClient();
      const { error } = await sb.auth.resetPasswordForEmail(email, { redirectTo: location.href.split('?')[0] });
      if (error) throw error;
    },

    async signOut() {
      const sb = getClient(); if (!sb) return;
      await sb.auth.signOut();
    },

    /* Visitor-facing: fetch a single published event by slug */
    async getPublishedEventBySlug(slug) {
      const sb = getClient(); if (!sb || !slug) return null;
      const { data, error } = await sb
        .from('events')
        .select('*')
        .eq('slug', slug)
        .eq('status', 'published')
        .maybeSingle();
      if (error || !data) return null;
      return mapRowToCampaign(data);
    },

    /* Privacy-safe anonymous analytics counter */
    async trackStat(eventId, metric) {
      const sb = getClient(); if (!sb || !eventId) return;
      if (!/^[0-9a-f-]{36}$/i.test(eventId)) return;
      try { await sb.rpc('increment_event_stat', { p_event_id: eventId, p_metric: metric }); } catch {}
    },

    /* Admin / Superadmin: list accessible events with live stats */
    async listAdminEvents() {
      const sb = getClient(); if (!sb) return [];
      const { data, error } = await sb
        .from('events')
        .select('*, event_stats(generated_count, downloaded_count, shared_count)')
        .order('updated_at', { ascending: false });
      if (error) throw error;
      return (data || []).map(mapRowToCampaign);
    },

    /* Upload frame PNG/WebP into user-scoped folder inside 'frames' bucket */
    async uploadFrameBlob(userId, slug, blob, ext = 'png') {
      const sb = getClient();
      const safeSlug = String(slug || 'frame').replace(/[^a-z0-9-]/gi, '').slice(0, 40) || 'frame';
      const path = `${userId}/${safeSlug}-${Date.now()}.${ext}`;
      const mime = ext === 'webp' ? 'image/webp' : ext === 'jpg' ? 'image/jpeg' : 'image/png';
      const { error } = await sb.storage.from('frames').upload(path, blob, { contentType: mime, upsert: true });
      if (error) throw error;
      const { data } = sb.storage.from('frames').getPublicUrl(path);
      return { path, publicUrl: data.publicUrl };
    },

    /* Insert or update event row */
    async saveEvent(campaign, userId) {
      const sb = getClient();
      const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(campaign.id || '');
      const payload = {
        slug: campaign.slug,
        brand_title: campaign.brandTitle,
        date_badge: campaign.dateBadge || '',
        brand_sub: campaign.brandSub || '',
        theme_accent: campaign.themeAccent || '#f5ce24',
        share_caption: campaign.shareCaption || '',
        file_prefix: campaign.filePrefix || campaign.slug,
        frame_url: campaign.frameUrl || '',
        frame_storage_path: campaign.frameStoragePath || '',
        width: campaign.width || 1440,
        height: campaign.height || 2560,
        slot: campaign.slot,
        text_config: campaign.text,
        permissions: campaign.permissions,
        status: campaign.status || 'draft'
      };
      if (isUuid) {
        const { data, error } = await sb.from('events').update(payload).eq('id', campaign.id).select('*, event_stats(generated_count, downloaded_count, shared_count)').single();
        if (error) throw error;
        return mapRowToCampaign(data);
      } else {
        payload.created_by = userId;
        const { data, error } = await sb.from('events').insert(payload).select('*, event_stats(generated_count, downloaded_count, shared_count)').single();
        if (error) throw error;
        return mapRowToCampaign(data);
      }
    },

    async deleteEvent(eventId, storagePath) {
      const sb = getClient();
      const { error } = await sb.from('events').delete().eq('id', eventId);
      if (error) throw error;
      if (storagePath) {
        try { await sb.storage.from('frames').remove([storagePath]); } catch {}
      }
    },

    /* Superadmin ONLY */
    async listProfiles() {
      const sb = getClient();
      const { data, error } = await sb.from('profiles').select('id,email,full_name,role,created_at').order('created_at', { ascending: false });
      if (error) throw error;
      return data || [];
    },

    async setUserRole(userId, newRole) {
      const sb = getClient();
      const { error } = await sb.rpc('superadmin_set_role', { p_user_id: userId, p_role: newRole });
      if (error) throw error;
    },

    async listAuditLogs(limit = 50) {
      const sb = getClient();
      const { data, error } = await sb.from('audit_logs').select('*').order('created_at', { ascending: false }).limit(limit);
      if (error) throw error;
      return data || [];
    }
  };
})(window);
