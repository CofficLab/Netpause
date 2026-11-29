/* Netpause marketing mockup builder — injects the menu bar popover into #app.
   Shared by every poster language. */

(function () {
  const PACKS = {
    zh: {
      running: '防火墙运行中',
      blocked: (n) => `已阻止 ${n} 个应用`,
      stop: '停止',
      filters: ['全部', '允许', '禁止'],
      blockedBadge: '已阻止',
      settings: '设置…',
      repair: '修复防火墙过滤器',
      quit: '退出 Netpause',
      allowed: '允许联网',
      dfilters: ['全部', '允许', '阻止'],
      dirs: ['全部', '入', '出'],
      page: (p, t) => `第 ${p}/12 页 · 共 ${t} 条`,
      inactive: '防火墙未生效',
      inactiveSub: '过滤器没有响应，可能未在拦截',
      warnTitle: '防火墙未生效',
      warnBody: '过滤器没有响应，网络流量可能没有被拦截。',
      warnHint: '修复后会重新创建过滤器配置；如果仍然无效，请重启 Netpause 或电脑。',
      repairBtn: '修复过滤器',
    },
    hant: {
      running: '防火牆執行中',
      blocked: (n) => `已阻止 ${n} 個應用`,
      stop: '停止',
      filters: ['全部', '允許', '禁止'],
      blockedBadge: '已阻止',
      settings: '設定…',
      repair: '修復防火牆過濾器',
      quit: '結束 Netpause',
      allowed: '允許聯網',
      dfilters: ['全部', '允許', '阻止'],
      dirs: ['全部', '入', '出'],
      page: (p, t) => `第 ${p}/12 頁 · 共 ${t} 條`,
      inactive: '防火牆未生效',
      inactiveSub: '過濾器沒有回應，可能未在攔截',
      warnTitle: '防火牆未生效',
      warnBody: '過濾器沒有回應，網路流量可能沒有被攔截。',
      warnHint: '修復後會重新建立過濾器設定；如果仍然無效，請重新啟動 Netpause 或電腦。',
      repairBtn: '修復過濾器',
    },
    ja: {
      running: 'ファイアウォール稼働中',
      blocked: (n) => `${n} 個のアプリをブロック中`,
      stop: '停止',
      filters: ['すべて', '許可', 'ブロック'],
      blockedBadge: 'ブロック中',
      settings: '設定…',
      repair: 'ファイアウォールフィルタを修復',
      quit: 'Netpause を終了',
      allowed: 'インターネット許可',
      dfilters: ['すべて', '許可', 'ブロック'],
      dirs: ['すべて', '受信', '送信'],
      page: (p, t) => `${p}/12 ページ · 全 ${t} 件`,
      inactive: 'ファイアウォール未稼働',
      inactiveSub: 'フィルタが応答していません',
      warnTitle: 'ファイアウォール未稼働',
      warnBody: 'フィルタが応答していません。ネットワーク通信がブロックされていない可能性があります。',
      warnHint: '修復するとフィルタ設定が再作成されます。改善しない場合は Netpause または Mac を再起動してください。',
      repairBtn: 'フィルタを修復',
    },
    es: {
      running: 'Cortafuegos activo',
      blocked: (n) => `${n} apps bloqueadas`,
      stop: 'Detener',
      filters: ['Todo', 'Permitido', 'Bloqueado'],
      blockedBadge: 'Bloqueada',
      settings: 'Ajustes…',
      repair: 'Reparar filtro de cortafuegos',
      quit: 'Salir de Netpause',
      allowed: 'Internet permitido',
      dfilters: ['Todo', 'Permitido', 'Bloqueado'],
      dirs: ['Todo', 'Entrada', 'Salida'],
      page: (p, t) => `Página ${p} de 12 · ${t} elementos`,
      inactive: 'Cortafuegos inactivo',
      inactiveSub: 'El filtro no responde',
      warnTitle: 'Cortafuegos inactivo',
      warnBody: 'El filtro no responde. Es posible que el tráfico de red no se esté bloqueando.',
      warnHint: 'La reparación recrea la configuración del filtro. Si sigue sin funcionar, reinicia Netpause o tu Mac.',
      repairBtn: 'Reparar filtro',
    },
    de: {
      running: 'Firewall aktiv',
      blocked: (n) => `${n} Apps blockiert`,
      stop: 'Stoppen',
      filters: ['Alle', 'Erlaubt', 'Blockiert'],
      blockedBadge: 'Blockiert',
      settings: 'Einstellungen…',
      repair: 'Firewall-Filter reparieren',
      quit: 'Netpause beenden',
      allowed: 'Internet erlaubt',
      dfilters: ['Alle', 'Erlaubt', 'Blockiert'],
      dirs: ['Alle', 'Eingehend', 'Ausgehend'],
      page: (p, t) => `Seite ${p} von 12 · ${t} Einträge`,
      inactive: 'Firewall inaktiv',
      inactiveSub: 'Der Filter reagiert nicht',
      warnTitle: 'Firewall inaktiv',
      warnBody: 'Der Filter reagiert nicht. Datenverkehr wird möglicherweise nicht blockiert.',
      warnHint: 'Die Reparatur erstellt die Filterkonfiguration neu. Falls es weiterhin nicht funktioniert, starte Netpause oder deinen Mac neu.',
      repairBtn: 'Filter reparieren',
    },
    fr: {
      running: 'Pare-feu actif',
      blocked: (n) => `${n} apps bloquées`,
      stop: 'Arrêter',
      filters: ['Tout', 'Autorisé', 'Bloqué'],
      blockedBadge: 'Bloquée',
      settings: 'Réglages…',
      repair: 'Réparer le filtre pare-feu',
      quit: 'Quitter Netpause',
      allowed: 'Internet autorisé',
      dfilters: ['Tout', 'Autorisé', 'Bloqué'],
      dirs: ['Tout', 'Entrant', 'Sortant'],
      page: (p, t) => `Page ${p} sur 12 · ${t} éléments`,
      inactive: 'Pare-feu inactif',
      inactiveSub: 'Le filtre ne répond pas',
      warnTitle: 'Pare-feu inactif',
      warnBody: 'Le filtre ne répond pas. Le trafic réseau n’est peut-être pas bloqué.',
      warnHint: 'La réparation recrée la configuration du filtre. Si le problème persiste, redémarrez Netpause ou votre Mac.',
      repairBtn: 'Réparer le filtre',
    },
    pt: {
      running: 'Firewall ativo',
      blocked: (n) => `${n} apps bloqueadas`,
      stop: 'Parar',
      filters: ['Tudo', 'Permitido', 'Bloqueado'],
      blockedBadge: 'Bloqueado',
      settings: 'Ajustes…',
      repair: 'Reparar filtro de firewall',
      quit: 'Sair do Netpause',
      allowed: 'Internet permitido',
      dfilters: ['Tudo', 'Permitido', 'Bloqueado'],
      dirs: ['Tudo', 'Entrada', 'Saída'],
      page: (p, t) => `Página ${p} de 12 · ${t} itens`,
      inactive: 'Firewall inativo',
      inactiveSub: 'O filtro não está respondendo',
      warnTitle: 'Firewall inativo',
      warnBody: 'O filtro não está respondendo. O tráfego de rede pode não estar sendo bloqueado.',
      warnHint: 'A reparação recria a configuração do filtro. Se ainda não funcionar, reinicie o Netpause ou o Mac.',
      repairBtn: 'Reparar filtro',
    },
    ko: {
      running: '방화벽 실행 중',
      blocked: (n) => `앱 ${n}개 차단됨`,
      stop: '정지',
      filters: ['전체', '허용', '차단'],
      blockedBadge: '차단됨',
      settings: '설정…',
      repair: '방화벽 필터 복구',
      quit: 'Netpause 종료',
      allowed: '인터넷 허용됨',
      dfilters: ['전체', '허용', '차단'],
      dirs: ['전체', '수신', '송신'],
      page: (p, t) => `${p}/12페이지 · 총 ${t}개`,
      inactive: '방화벽 비활성',
      inactiveSub: '필터가 응답하지 않습니다',
      warnTitle: '방화벽 비활성',
      warnBody: '필터가 응답하지 않습니다. 네트워크 트래픽이 차단되지 않을 수 있습니다.',
      warnHint: '복구하면 필터 구성이 다시 생성됩니다. 계속 문제가 있으면 Netpause 또는 Mac을 재시동하세요.',
      repairBtn: '필터 복구',
    },
    en: {
      running: 'Firewall running',
      blocked: (n) => `${n} apps blocked`,
      stop: 'Stop',
      filters: ['All', 'Allowed', 'Blocked'],
      blockedBadge: 'Blocked',
      settings: 'Settings…',
      repair: 'Repair Firewall Filter',
      quit: 'Quit Netpause',
      allowed: 'Internet allowed',
      dfilters: ['All', 'Allowed', 'Blocked'],
      dirs: ['All', 'In', 'Out'],
      page: (p, t) => `Page ${p} of 12 · ${t} items`,
      inactive: 'Firewall inactive',
      inactiveSub: "The filter isn't responding",
      warnTitle: 'Firewall inactive',
      warnBody: 'The filter is not responding. Network traffic may not be blocked.',
      warnHint: "Repairing recreates the filter configuration. If it still doesn't work, restart Netpause or your Mac.",
      repairBtn: 'Repair Filter',
    },
  };

  const P = (cfg) => PACKS[cfg.lang] || PACKS.zh;

  const icon = (name, cls) =>
    `<img class="${cls || 'p-app-icon'}" src="../../assets/apps/${name}.png" alt="">`;

  const header = () => `
    <div class="p-head">
      <img class="p-icon" src="../../assets/netpause-icon.png" alt="">
      <div class="p-titles"><b>Netpause</b><span>v3.2.3</span></div>
    </div>`;

  const statusRow = (p, cfg) => {
    const err = cfg.status === 'error';
    return `
    <div class="p-status">
      <i class="p-dot${err ? ' err' : ''}"></i>
      <div class="p-status-text">
        <b>${err ? p.inactive : p.running}</b>
        <span>${err ? p.inactiveSub : p.blocked(cfg.blocked)}</span>
      </div>
      <span class="p-stop">${p.stop}</span>
    </div>`;
  };

  const tabs = (p, sel) => `
    <div class="p-tabs">
      <div class="seg">${p.filters
        .map((f, i) => `<span class="${i === sel ? 'on' : ''}">${f}</span>`)
        .join('')}</div>
    </div>`;

  const footer = (p) => `
    <div class="p-foot">
      <div>${p.settings}</div>
      <div>${p.repair}</div>
      <div>${p.quit}</div>
    </div>`;

  const listRows = (p, cfg) =>
    cfg.rows
      .map(
        (r) => `
    <div class="p-row">${icon(r.icon)}<span class="p-name">${r.name}</span>${
          r.blocked ? `<span class="p-badge">${p.blockedBadge}</span>` : ''
        }${r.speed ? `<span class="p-speed">${r.speed}</span>` : ''}</div>`
      )
      .join('');

  const chipRow = (items, sel, toolSvg) => `
    <div class="d-bar">${items
      .map((t, i) => `<span class="chip${i === sel ? ' on' : ''}">${t}</span>`)
      .join('')}${toolSvg}</div>`;

  const SVG_CLEAR =
    '<svg class="d-tool" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M9 9l6 6M15 9l-6 6"/></svg>';
  const SVG_EXPORT =
    '<svg class="d-tool" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v10"/><path d="M8 10l4 4 4-4"/><path d="M5 19h14"/></svg>';
  const SVG_BACK =
    '<svg class="d-back" viewBox="0 0 10 16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M8 2L2 8l6 6"/></svg>';
  const SVG_CLOSE =
    '<svg class="d-close" viewBox="0 0 16 16" fill="#ff3b30"><circle cx="8" cy="8" r="7.4"/><path d="M5.2 5.2l5.6 5.6M10.8 5.2l-5.6 5.6" stroke="#fff" stroke-width="1.5" stroke-linecap="round"/></svg>';

  const detailBody = (p, cfg) => {
    const d = cfg.detail;
    const events = cfg.events
      .map(
        (e) => `
      <div class="d-event"><i></i><span class="t">${e.t}</span><span class="a">${e.a}</span><span class="p">${e.port} ↓</span></div>`
      )
      .join('');
    return `
    <div class="d-head">${SVG_BACK}<span class="d-title">${d.name}</span>${SVG_CLOSE}</div>
    <div class="d-app">${icon(d.icon, 'p-app-icon')}
      <div class="d-meta"><b>${d.bundle}</b><span>${p.allowed}</span></div>
    </div>
    ${chipRow(p.dfilters, 0, SVG_CLEAR)}
    ${chipRow(p.dirs, 0, SVG_EXPORT)}
    <div class="d-events">${events}</div>
    <div class="d-pager"><span class="chev">‹</span><span>${p.page(1, 91)}</span><span class="chev">›</span></div>`;
  };

  const warningBody = (p) => `
    <div class="w-wrap">
      <div class="w-card">
        <div class="w-badge">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3.5L22 20H2L12 3.5z"/><path d="M12 10v4.5"/><circle cx="12" cy="17.4" r="0.5" fill="currentColor" stroke="none"/></svg>
        </div>
        <b>${p.warnTitle}</b>
        <p>${p.warnBody}</p>
        <p class="w-hint">${p.warnHint}</p>
        <div class="w-btn">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12a8 8 0 1 1-2.3-5.6"/><path d="M20 4v4.5h-4.5"/></svg>
          ${p.repairBtn}
        </div>
      </div>
    </div>`;

  window.renderNetpause = function (cfg) {
    const p = P(cfg);
    let html = header() + statusRow(p, cfg);
    if (cfg.view === 'detail') html += detailBody(p, cfg) + footer(p);
    else if (cfg.view === 'warning') html += warningBody(p) + footer(p);
    else html += tabs(p, cfg.tab || 0) + `<div class="p-list">${listRows(p, cfg)}</div>` + footer(p);
    document.getElementById('app').innerHTML = html;
  };
})();
