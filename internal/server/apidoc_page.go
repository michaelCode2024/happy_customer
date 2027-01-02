package server

import "html/template"

// openAPIPage is the reader-facing shell around the rendered Markdown. It is a
// single self-contained document: no CDN, no external CSS or JS, so an instance
// behind an air gap renders the same as a public one.
var openAPIPage = template.Must(template.New("openapi").Parse(`<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light">
<title>{{.Title}}</title>
<link rel="canonical" href="https://chat.kitspry.com/docs">
<link rel="icon" type="image/png" sizes="64x64" href="/website/favicon-64.png?v=20261227a">
<link rel="icon" type="image/svg+xml" href="/website/logo.svg?v=20261227a">
<link rel="shortcut icon" href="/favicon.ico?v=20261227a">
<script src="https://kitspry.com/api/pulse/sdk.js" defer></script>
<style>
:root{
  --bg:#FAF8FF; --sidebar-bg:#F7F8FC; --panel:#FFFFFF; --ink:#131B2E; --ink2:#2E364D; --muted:#64748B;
  --line:#E2E7FF; --line2:#D4DCFA; --brand:#635BFF; --brand-deep:#5347EE; --brand-soft:#EEF0FF;
  --brand-grad:linear-gradient(135deg,#635BFF 0%,#5347EE 50%,#7928CA 100%);
  --code-bg:#0F172A; --code-bar:#1E293B;
  --font-sans:-apple-system,BlinkMacSystemFont,'SF Pro Text','SF Pro Display','Inter','PingFang SC','Hiragino Sans GB','Microsoft YaHei UI','Microsoft YaHei','Segoe UI','Hiragino Sans','Yu Gothic UI','Apple SD Gothic Neo','Malgun Gothic',sans-serif;
  --font-mono:'SF Mono',ui-monospace,SFMono-Regular,Menlo,Monaco,Consolas,'Liberation Mono',monospace;
  --shadow:0 1px 2px rgba(19,27,46,.04),0 12px 32px -12px rgba(99,91,255,.10);
}
*{box-sizing:border-box}
[hidden]{display:none !important}
/* 原生锚点一次定位，避免滚动经过的每个标题依次触发目录跟随。 */
html{scroll-behavior:auto;scrollbar-gutter:stable}
body{margin:0;background:var(--bg);color:var(--ink);font:14.5px/1.75 var(--font-sans);-webkit-font-smoothing:antialiased}
a{color:var(--brand);text-decoration:none}
a:hover{text-decoration:underline}
::selection{background:#E0E7FF}

/* ---------- 52px 100% 全宽磨砂吸顶顶栏（方案 A 定稿） ---------- */
header.top{position:sticky;top:0;z-index:40;height:52px;background:rgba(255,255,255,.88);
  backdrop-filter:saturate(180%) blur(14px);-webkit-backdrop-filter:saturate(180%) blur(14px);border-bottom:1px solid var(--line)}
.bar{width:100%;max-width:none;margin:0;padding:0 20px;height:52px;display:flex;align-items:center;gap:14px}
.brand{display:flex;align-items:center;gap:10px;color:inherit;min-width:0;flex-shrink:0;white-space:nowrap}
.brand:hover{text-decoration:none}
.mark{width:30px;height:30px;flex:none;display:block;border-radius:50%;object-fit:cover;filter:drop-shadow(0 4px 10px rgba(99,91,255,.2))}
.brand-name{font-size:15px;font-weight:800;letter-spacing:-.02em;white-space:nowrap;color:var(--ink)}
.brand-sub{margin-left:-6px;font-size:15px;font-weight:800;color:var(--ink);white-space:nowrap}
.top-meta{display:flex;align-items:center;gap:8px;flex-shrink:0}
.pill{display:inline-block;font:700 11px/1 var(--font-mono);letter-spacing:.04em;white-space:nowrap;
  padding:4px 8px;border-radius:999px;background:var(--brand-soft);color:var(--brand-deep);border:1px solid #D8E0FF}
.top-links{margin-left:auto;display:flex;align-items:center;gap:10px;font-size:13px;flex-shrink:0}
/* 彩色矢量国旗浮层语言切换器（全自营统一规范，杜绝原生 select 黑字 CN） */
.ks-lang-dd{position:relative;display:inline-flex;align-items:center;flex-shrink:0}
.ks-lang-trigger{list-style:none;outline:none;display:inline-flex;align-items:center;gap:7px;height:32px;padding:0 10px 0 8px;
  border-radius:8px;background:#FFFFFF;border:1px solid var(--line);color:var(--ink);font-size:12.5px;font-weight:600;line-height:1;
  cursor:pointer;user-select:none;white-space:nowrap;box-shadow:0 1px 2px rgba(19,27,46,.04);transition:border-color .15s,background-color .15s,box-shadow .15s}
.ks-lang-trigger::-webkit-details-marker{display:none}
.ks-lang-trigger:hover{border-color:#A5B4FC;background:#FAF8FF}
.ks-lang-dd[open] .ks-lang-trigger{border-color:var(--brand);box-shadow:0 0 0 3px rgba(99,91,255,.14)}
.ks-lang-flag{width:19px;height:14px;border-radius:3px;flex:none;display:block;box-shadow:0 0 0 1px rgba(15,23,42,.12)}
.ks-lang-chev{width:12px;height:12px;stroke:#64748B;fill:none;stroke-width:2.2;flex:none;transition:transform .16s}
.ks-lang-dd[open] .ks-lang-chev{transform:rotate(180deg);stroke:var(--brand)}
.ks-lang-menu{position:absolute;top:calc(100% + 8px);right:0;z-index:90;min-width:220px;padding:6px;border-radius:12px;
  background:#FFFFFF;border:1px solid var(--line);box-shadow:0 16px 38px -8px rgba(19,27,46,.16);display:flex;flex-direction:column;gap:3px}
.ks-doc-dd{margin:14px 12px 0;flex:none}
.ks-doc-dd .ks-lang-trigger{width:100%;height:42px;justify-content:flex-start;padding:0 10px;gap:8px}
.ks-doc-dd .ks-lang-chev{margin-left:auto}
.ks-doc-dd .ks-lang-item{justify-content:flex-start;gap:8px;min-height:40px;padding:4px 8px}
.ks-doc-dd .ks-lang-menu{right:0;left:0;min-width:0;max-height:min(434px,60dvh);overflow-y:auto;gap:2px}
.top-links .ks-lang-trigger{height:30px;border-radius:999px}
.ks-lang-trigger:focus-visible{outline:2px solid var(--brand);outline-offset:2px}
.ks-lang-item{width:100%;border:0;background:transparent;cursor:pointer;display:flex;align-items:center;justify-content:space-between;
  gap:10px;padding:7px 10px;border-radius:8px;color:var(--ink);font:500 12.8px/1.25 var(--font-sans);white-space:nowrap;text-align:left;text-decoration:none}
.ks-lang-item:hover{background:#F4F5FF;text-decoration:none}
.ks-lang-item.is-active{background:var(--brand-soft);color:var(--brand-deep);font-weight:700}
.ks-lang-left{display:inline-flex;align-items:center;gap:8px;white-space:nowrap}
.ks-lang-sub{font-size:11.5px;color:#94A3B8;font-weight:500}
.ks-lang-item.is-active .ks-lang-sub{color:var(--brand)}
.top-cta{display:inline-flex;align-items:center;height:30px;padding:0 14px;border-radius:999px;
  background:var(--brand-grad);color:#FFFFFF !important;font-size:12.5px;font-weight:600;white-space:nowrap;flex-shrink:0;
  border:1px solid rgba(76,66,230,.35);box-shadow:inset 0 1px 0 rgba(255,255,255,.22),0 1px 2px rgba(19,27,46,.12),0 2px 6px -1px rgba(88,78,242,.22)}
.top-cta:hover{text-decoration:none !important;background:linear-gradient(180deg,#5f56fa 0%,#4c42e6 100%)}

/* ---------- 100% 视口全屏三栏工作台布局（左搜索分类目录 + 中流式正文与代码 + 右本页目录） ---------- */
.wrap{width:100%;max-width:none;margin:0;padding:0;min-height:calc(100dvh - 52px);
  display:grid;grid-template-columns:276px minmax(0,1fr) 228px;gap:0;align-items:stretch}

/* ---------- 左栏（276px 浅灰磨砂分组导航 + 业务分组立体图标） ---------- */
.side{position:sticky;top:52px;display:flex;flex-direction:column;height:calc(100dvh - 52px);
  background:var(--sidebar-bg);border-right:1px solid var(--line)}
.search{position:relative;padding:14px 12px;flex:none}
.search svg{position:absolute;left:22px;top:24px;width:14px;height:14px;stroke:#94A3B8;fill:none;stroke-width:2.2}
#doc-search{width:100%;height:34px;padding:0 28px 0 31px;border:1px solid var(--line);border-radius:9px;
  background:#FFFFFF;font:inherit;font-size:12.8px;color:var(--ink);outline:none}
#doc-search:focus{border-color:var(--brand);box-shadow:0 0 0 3px rgba(99,91,255,.12)}
#doc-search::-webkit-search-cancel-button{display:none}
.kbd{position:absolute;right:20px;top:23px;font:600 10px/1 var(--font-mono);color:#94A3B8;
  border:1px solid var(--line);border-radius:5px;padding:2px 5px;background:#FAF8FF;pointer-events:none}
#doc-search:focus ~ .kbd{opacity:0}
.results{position:absolute;left:12px;top:56px;z-index:30;width:390px;max-width:calc(100vw - 32px);
  background:#FFFFFF;border:1px solid var(--line2);
  border-radius:12px;box-shadow:0 16px 38px -10px rgba(19,27,46,.22);max-height:min(58vh,460px);overflow:auto;padding:6px}
.hit{display:block;padding:8px 10px;border-radius:8px;color:inherit}
.hit:hover,.hit.is-cursor{background:var(--brand-soft);text-decoration:none}
.hit-top{display:flex;align-items:center;gap:7px;margin-bottom:2px}
.hit-sec{font-size:11.5px;color:var(--brand-deep);font-weight:700;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.hit-kind{font-size:10px;color:var(--muted);border:1px solid var(--line);border-radius:4px;padding:1px 5px;flex:none}
.hit-text{display:block;font-size:12.5px;line-height:1.55;color:var(--ink2);
  display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
.hit-text mark{background:#FEF08A;color:inherit;border-radius:2px;padding:0 1px}
.no-hit{padding:14px 12px;color:var(--muted);font-size:13px;text-align:center}
.toc,.onpage-toc{scrollbar-gutter:stable;overflow-anchor:none;overscroll-behavior:contain}
.toc{overflow-y:auto;padding:0 12px 28px;min-height:0;overscroll-behavior:contain;scrollbar-width:thin;scrollbar-color:rgba(148,163,184,.35) transparent}
.toc::-webkit-scrollbar{width:4px}
.toc::-webkit-scrollbar-thumb{background:rgba(148,163,184,.35);border-radius:99px}
.nav-group{margin-bottom:8px;border:1px solid var(--line);border-radius:13px;padding:6px 6px 7px;
  background:var(--panel);box-shadow:0 1px 2px rgba(19,27,46,.04)}
.nav-group.is-collapsed,.nav-group:has(.nav-sub:empty){padding-block:0;margin-bottom:2px;border-color:transparent;background:transparent;box-shadow:none}
.nav-group:has(.nav-sub:empty) .nav-fold,.nav-sub:empty{display:none}
.nav-row{display:flex;align-items:center;border-radius:9px}
.nav-row:hover{background:rgba(226,231,255,.45)}
.nav-row a.lv2{flex:1;min-width:0;min-height:38px;display:flex;align-items:center;gap:8px;padding:4px 8px;font-size:12.5px;line-height:22px;font-weight:700;
  color:#1E293B;border-radius:9px;overflow:hidden}
.nav-row a.lv2:hover{text-decoration:none;color:var(--brand-deep)}
.lv2-text{min-width:0;overflow-wrap:anywhere;line-height:1.5}
.doc-icon{display:block;flex:none;width:30px;height:30px;overflow:hidden;mix-blend-mode:multiply;pointer-events:none}
h1 .doc-icon,h2 .doc-icon{display:inline-block;vertical-align:middle;margin-right:10px}
h1 .doc-icon{width:40px;height:40px;margin-right:12px}
.nav-fold{flex:none;width:22px;height:24px;margin-right:2px;display:grid;place-items:center;border:0;
  background:transparent;cursor:pointer;border-radius:6px;color:#94A3B8;padding:0}
.nav-fold:hover{background:rgba(226,231,255,.6);color:#475569}
.nav-fold svg{width:12px;height:12px;stroke:currentColor;fill:none;stroke-width:2;transition:transform .16s}
.nav-group.is-collapsed .nav-fold svg{transform:rotate(-90deg)}
.nav-sub{display:flex;flex-direction:column;gap:2px;margin-top:3px}
.nav-group.is-collapsed .nav-sub{display:none}
.nav-sub a.lv3{position:relative;display:block;padding:6px 9px 6px 12px;min-height:33px;font-size:13px;line-height:1.5;font-weight:500;color:#475569;border-radius:8px;
  overflow-wrap:anywhere}
.nav-sub a.lv3:hover{background:rgba(226,231,255,.45);color:var(--brand-deep);text-decoration:none}
.nav-sub a.lv3.is-active{color:var(--brand);background:var(--brand-soft);text-shadow:0 0 .45px currentColor}
.nav-sub a.lv3.is-active::before{content:'';position:absolute;left:0;top:6px;bottom:6px;width:3px;border-radius:99px;background:var(--brand)}
.nav-row:has(a.lv2.is-active){background:var(--brand-soft)}
.nav-row a.lv2.is-active{color:var(--brand)}

/* ---------- 中栏（流式全宽自适应正文、参数表与多语言代码块） ---------- */
.doc-center{background:var(--panel);min-width:0;display:flex;flex-direction:column;justify-content:space-between}
article{overflow-wrap:anywhere;padding:26px 40px 56px;min-width:0;width:100%}
.doc-breadcrumb{display:inline-flex;align-items:center;gap:7px;font-size:12px;font-weight:600;color:var(--muted);margin-bottom:8px}
.doc-breadcrumb-cur{color:var(--brand-deep);font-weight:700}
.doc-ref-pill{display:inline-flex;align-items:center;padding:1.5px 8px;border-radius:6px;background:var(--brand-soft);
  border:1px solid #D8E0FF;color:var(--brand-deep);font-size:12.5px;font-weight:600;text-decoration:none}
.doc-ref-pill:hover{background:#E0E7FF;text-decoration:none}
.doc-meta{color:var(--muted);font-size:13px;margin:0 0 20px;padding-bottom:14px;
  border-bottom:1px solid var(--line);line-height:1.85}
.doc-meta strong{color:#334155;font-weight:700}
h1{font-size:26px;line-height:1.3;letter-spacing:-.02em;margin:6px 0 12px;font-weight:800;color:var(--ink)}
h2{font-size:20px;margin:42px 0 14px;padding-bottom:10px;border-bottom:1px solid var(--line);
  scroll-margin-top:70px;position:relative;font-weight:700;color:var(--ink)}
h3{font-size:16px;margin:28px 0 10px;color:#131B2E;scroll-margin-top:70px;position:relative;font-weight:700}
h4{font-size:14.5px;margin:20px 0 8px;color:#1E293B}
.hlink{margin-left:8px;color:#CBD5E1;font-weight:400;opacity:0;transition:opacity .12s;font-size:.9em}
h2:hover .hlink,h3:hover .hlink,.hlink:focus{opacity:1}
.hlink:hover{color:var(--brand);text-decoration:none}
p{margin:11px 0;color:#232F45}
p.label{margin:20px 0 8px;font-size:13.5px;color:#131B2E}
ul,ol{margin:10px 0 14px;padding-left:22px}
li{margin:5px 0;color:#232F45}
li::marker{color:#94A3B8}
code{font-family:var(--font-mono);font-size:.875em;
  background:#F2F3FF;padding:1.5px 6px;border-radius:5px;color:#2E2787;border:1px solid #E2E7FF}
a code{color:var(--brand-deep)}
.note{background:#F5F4FF;border:1px solid #DCE0FF;border-left:3px solid var(--brand);border-radius:11px;
  padding:12px 16px;margin:16px 0 20px;color:#1E293B;font-size:13.8px}
.note code{background:#E8EBFF;border-color:#D0D7FF}
.note a{text-decoration:underline}

/* ---------- 右栏（228px 吸顶本页目录 TOC，实时滚动高亮） ---------- */
.onpage-toc{position:sticky;top:52px;height:calc(100dvh - 52px);overflow-y:auto;background:var(--bg);
  border-left:1px solid var(--line);padding:22px 18px 36px;scrollbar-width:thin;scrollbar-color:rgba(148,163,184,.3) transparent}
.onpage-toc::-webkit-scrollbar{width:4px}
.onpage-toc::-webkit-scrollbar-thumb{background:rgba(148,163,184,.3);border-radius:99px}
.rtoc-title{font-size:11.5px;font-weight:800;letter-spacing:.04em;color:var(--muted);margin-bottom:10px;text-transform:uppercase}
.rtoc-list{display:flex;flex-direction:column;border-left:1px solid var(--line)}
.rtoc-link{display:block;padding:4px 8px 4px 13px;margin-left:-1px;border-left:2px solid transparent;
  font-size:12.5px;line-height:1.45;color:#475569;overflow-wrap:anywhere;transition:color .14s,border-color .14s}
.rtoc-link.rtoc-lv3{padding-left:23px;font-size:12px;color:#64748B}
.rtoc-link:hover{color:var(--brand-deep);text-decoration:none}
.rtoc-link.is-active{color:var(--brand-deep);text-shadow:0 0 .45px currentColor;border-left-color:var(--brand)}

/* ---------- Luminous 参数字典表 ---------- */
.table-wrap{overflow-x:auto;margin:14px 0 22px;border:1px solid var(--line);border-radius:12px;background:#FFFFFF}
table{width:100%;border-collapse:collapse;font-size:13.5px}
th{background:#F2F3FF;color:#131B2E;font-weight:700;text-align:left;padding:10px 14px;
  border-bottom:1px solid var(--line);white-space:nowrap;vertical-align:middle}
td{padding:10px 14px;border-bottom:1px solid #EEF1FA;vertical-align:middle;color:#2B3648;line-height:1.65}
.nb{white-space:nowrap}
tbody tr:last-child td{border-bottom:0}
tbody tr:hover{background:#FAF9FF}
td code,th code{white-space:nowrap}

/* ---------- code ---------- */
.code{margin:16px 0 22px;border-radius:12px;overflow:hidden;background:var(--code-bg);
  border:1px solid #0a1421;box-shadow:0 6px 20px -12px rgba(15,26,43,.6)}
.code-bar{display:flex;align-items:center;justify-content:space-between;gap:10px;
  padding:7px 10px 7px 14px;background:var(--code-bar);border-bottom:1px solid #1c2c46}
.code-lang{font:600 10.5px/1 ui-monospace,Consolas,monospace;letter-spacing:.1em;color:#7e95b8;text-transform:uppercase}
.code-actions{display:flex;gap:6px;flex:none}
.code-tabs{display:flex;gap:2px;flex:1;min-width:0;overflow-x:auto;scrollbar-width:none}
.code-tabs::-webkit-scrollbar{display:none}
.code-tab{appearance:none;border:0;background:transparent;color:#7e95b8;
  font:600 11.5px/1 inherit;padding:6px 9px;border-radius:6px;cursor:pointer;white-space:nowrap;
  transition:background .12s,color .12s}
.code-tab:hover{color:#cfe0f7;background:#1a2a41}
.code-tab.is-on{color:#eaf2ff;background:#22354f}
.code-tab:focus-visible{outline:2px solid #3f63a0;outline-offset:-2px}
pre[hidden]{display:none}
.code-btn{appearance:none;border:1px solid #29394f;background:#1a2a41;color:#b6c8e0;
  font:500 12px/1 inherit;padding:5px 9px;border-radius:6px;cursor:pointer;transition:background .12s,color .12s}
.code-btn:hover{background:#243650;color:#eaf1fc;border-color:#3a5075}
.code-btn:active{transform:translateY(.5px)}
.code-btn.is-done{color:#7ee2a8;border-color:#2b6247;background:#16301f}
.code-try{color:#a9c6ff;border-color:#314d79}
pre{margin:0;padding:14px 16px;overflow:auto;background:var(--code-bg)}
pre code{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:12.8px;line-height:1.72;
  color:#dbe6f5;background:none;border:0;padding:0;white-space:pre}
.j-key{color:#8fb6ff}
.j-str{color:#a8e6b4}
.j-num{color:#f3c88a}
.j-lit{color:#d6a8ff}
.j-kw{color:#7fb6ff}
.j-pun{color:#7d90ac}
.c-cmt{color:#6a7f9c;font-style:italic}
.h-path{color:#cfe1ff}
.h-ver{color:#5f7699}
.h-key{color:#8fb6ff}
.h-val{color:#a8e6b4}
.code .m{min-width:auto;padding:2px 7px;font-size:10.5px;vertical-align:1px}
.code .m-get{background:#12351f;color:#7ee2a8}
.code .m-post{background:#12294d;color:#8fb6ff}
.code .m-put{background:#2a1f45;color:#c9a8ff}
.code .m-patch{background:#3a2a12;color:#f0c07a}
.code .m-delete{background:#3a1a1a;color:#f19a96}

/* ---------- method pills ---------- */
.m{display:inline-block;min-width:56px;text-align:center;font:700 11px/1 ui-monospace,Consolas,monospace;
  padding:5px 7px;border-radius:6px;letter-spacing:.04em}
.m-get{background:#e4f6ea;color:#137a3c}
.m-post{background:#e6efff;color:#1a4fc4}
.m-patch{background:#fdf1e2;color:#9a5b12}
.m-put{background:#f0e9fb;color:#6334ad}
.m-delete{background:#fdeaea;color:#b3261e}

/* ---------- try panel ---------- */
.try-panel{border-top:1px solid #1c2c46;background:#111d2e;padding:12px 14px 14px;
  display:flex;flex-direction:column;gap:9px}
.try-row{display:grid;grid-template-columns:1fr 1fr;gap:9px}
.try-field{display:flex;flex-direction:column;gap:4px;min-width:0}
.try-field span{font:600 10.5px/1 ui-monospace,monospace;letter-spacing:.08em;color:#7e95b8;text-transform:uppercase}
.try-in{width:100%;height:30px;padding:0 9px;border-radius:6px;border:1px solid #2a3c55;
  background:#0c1725;color:#dbe6f5;font:12.5px ui-monospace,Consolas,monospace;outline:none}
.try-in:focus{border-color:#3f63a0;box-shadow:0 0 0 2px #1b2c45}
.try-req{width:100%;min-height:132px;resize:vertical;padding:9px;border-radius:6px;border:1px solid #2a3c55;
  background:#0c1725;color:#dbe6f5;font:12.5px/1.6 ui-monospace,Consolas,monospace;outline:none}
.try-req:focus{border-color:#3f63a0;box-shadow:0 0 0 2px #1b2c45}
.try-params{display:flex;flex-direction:column;gap:6px}
.try-params-head{display:flex;align-items:center;justify-content:space-between;gap:8px}
.try-params-head > span{font:600 10.5px/1 ui-monospace,monospace;letter-spacing:.08em;color:#7e95b8;text-transform:uppercase}
.try-add{padding:4px 8px;font-size:11.5px}
.try-param-rows{display:flex;flex-direction:column;gap:6px}
.try-param{display:grid;grid-template-columns:1fr 1fr 26px;gap:6px;align-items:center}
.try-del{appearance:none;width:26px;height:30px;padding:0;border-radius:6px;border:1px solid #2a3c55;
  background:#1a2a41;color:#93a7c2;font:14px/1 inherit;cursor:pointer}
.try-del:hover{background:#3a1a1a;border-color:#5c2a2a;color:#f19a96}
.try-foot{display:flex;align-items:center;gap:10px}
.try-send{background:#22406b;border-color:#2f578f;color:#dce9ff}
.try-send:hover{background:#2a4d80}
.try-send[disabled]{opacity:.6;cursor:progress}
.try-hint{font-size:11.5px;color:#7189a8}
.try-out{font-size:12.5px}
.try-status{display:flex;align-items:center;gap:9px;margin:2px 0 7px}
.st{font:600 11px/1 ui-monospace,monospace;padding:4px 8px;border-radius:5px}
.st-ok{background:#12351f;color:#7ee2a8}
.st-err{background:#3a1a1a;color:#f19a96}
.try-ms{color:#7189a8;font-size:11.5px}
pre.try-body{margin:0;background:#0c1725;border:1px solid #22324a;border-radius:7px;max-height:340px}

/* ---------- footer + to top ---------- */
footer{padding:20px 48px 34px;border-top:1px solid var(--line);background:#FAF8FF;color:var(--muted);font-size:12.5px;
  display:flex;justify-content:space-between;gap:10px;flex-wrap:wrap}
footer a{color:var(--brand-deep)}
#to-top{position:fixed;right:22px;bottom:22px;width:38px;height:38px;border-radius:10px;border:1px solid var(--line);
  background:#fff;color:#475467;display:grid;place-items:center;cursor:pointer;opacity:0;pointer-events:none;
  transition:opacity .18s,transform .18s;box-shadow:var(--shadow);z-index:35}
#to-top.show{opacity:1;pointer-events:auto}
#to-top:hover{color:var(--brand);border-color:#A5B4FC}
#to-top svg{width:16px;height:16px;stroke:currentColor;fill:none;stroke-width:2}

/* ---------- responsive ---------- */
@media (max-width:1200px){
  .wrap{grid-template-columns:248px minmax(0,1fr)}
  .onpage-toc{display:none}
}
@media (max-width:980px){
  .wrap{grid-template-columns:1fr}
  .side{position:static;height:auto;border-right:0;border-bottom:1px solid var(--line)}
  .toc{max-height:260px}
  article{padding:20px 22px 40px}
  footer{padding:18px 22px 30px}
}
@media (max-width:820px){
  .bar{padding:0 14px;gap:8px}
  .brand-sub,.top-meta{display:none}
  article{padding:16px 16px 32px}
  h1{font-size:23px}
  h2{font-size:18px}
  .code-bar{padding:6px 8px 6px 6px;gap:6px}
  .code-tab{padding:6px 7px;font-size:11px}
  .code-btn{padding:5px 7px;font-size:11.5px}
  .try-row{grid-template-columns:1fr}
  .table-wrap{border:0;background:transparent;overflow:visible}
  .table-wrap table,.table-wrap thead,.table-wrap tbody,.table-wrap tr,.table-wrap td{display:block;width:100%}
  .table-wrap thead{display:none}
  .table-wrap tr{border:1px solid var(--line);border-radius:10px;margin-bottom:10px;background:#fff;overflow:hidden}
  .table-wrap td{border:0;padding:7px 12px;display:grid;grid-template-columns:92px minmax(0,1fr);white-space:normal;gap:10px;align-items:baseline}
  .table-wrap td+td{border-top:1px solid #f1f5fa}
  .table-wrap td::before{content:attr(data-label);color:var(--muted);font-size:11.5px;font-weight:600;
    letter-spacing:.02em;overflow-wrap:anywhere}
  .table-wrap td code{white-space:normal;overflow-wrap:anywhere}
}
@media (max-width:440px){
  #docs-lang-label{display:none}
  .bar{padding:0 10px}
  .top-links{gap:6px}
  .top-cta{padding:0 9px}
  .top-links .ks-lang-menu{right:-64px}
}
@media print{
  header.top,.side,.onpage-toc,#to-top,footer{display:none}
  .wrap{display:block;padding:0}
  article{border:0;box-shadow:none;padding:0}
  .code{break-inside:avoid}
  .table-wrap{break-inside:avoid}
}
</style>
</head>
<body>
<header class="top"><div class="bar">
  <a class="brand" href="/">
    <img class="mark" src="/website/logo.png?v=20261227a" width="30" height="30" alt="KeenChat">
    <span class="brand-name">KeenChat</span>
    <span class="brand-sub" data-doc-i18n="brandSub">· 开发者文档</span>
  </a>
  {{if .Version}}<div class="top-meta"><span class="pill">{{.Version}}</span></div>{{end}}
  <div class="top-links">
    <details id="docs-lang-dd" class="ks-lang-dd">
      <summary class="ks-lang-trigger" aria-label="Language">
        <span id="docs-lang-flag" aria-hidden="true"></span>
        <span id="docs-lang-label">简体中文</span>
        <svg class="ks-lang-chev" viewBox="0 0 16 16" aria-hidden="true"><path d="M4 6l4 4 4-4"/></svg>
      </summary>
      <div class="ks-lang-menu" role="menu">
        <button type="button" class="ks-lang-item" data-lang="zh"><span class="ks-lang-left"><span data-flag="zh"></span><span>简体中文</span></span><span class="ks-lang-sub">Chinese</span></button>
        <button type="button" class="ks-lang-item" data-lang="en"><span class="ks-lang-left"><span data-flag="en"></span><span>English</span></span><span class="ks-lang-sub">英语</span></button>
        <button type="button" class="ks-lang-item" data-lang="es"><span class="ks-lang-left"><span data-flag="es"></span><span>Español</span></span><span class="ks-lang-sub">西语</span></button>
        <button type="button" class="ks-lang-item" data-lang="ja"><span class="ks-lang-left"><span data-flag="ja"></span><span>日本語</span></span><span class="ks-lang-sub">日语</span></button>
        <button type="button" class="ks-lang-item" data-lang="ko"><span class="ks-lang-left"><span data-flag="ko"></span><span>한국어</span></span><span class="ks-lang-sub">韩语</span></button>
        <button type="button" class="ks-lang-item" data-lang="pt"><span class="ks-lang-left"><span data-flag="pt"></span><span>Português</span></span><span class="ks-lang-sub">葡语</span></button>
      </div>
    </details>
    <a class="top-cta" href="/console/?surface=agent" data-doc-i18n="openConsole">进入工作台</a>
  </div>
</div></header>

<div class="wrap">
  <aside class="side">
    <details id="doc-switch-dd" class="ks-lang-dd ks-doc-dd">
      <summary class="ks-lang-trigger" aria-label="切换文档">
        {{range .Docs}}{{if .Active}}{{.Icon}}<span>{{.Label}}</span>{{end}}{{end}}
        <svg class="ks-lang-chev" viewBox="0 0 16 16" aria-hidden="true"><path d="M4 6l4 4 4-4"/></svg>
      </summary>
      <div class="ks-lang-menu" role="menu">
        {{range .Docs}}<a class="ks-lang-item{{if .Active}} is-active{{end}}" href="/docs/{{.Slug}}">{{.Icon}}{{.Label}}</a>{{end}}
      </div>
    </details>
    <div class="search">
      <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="M20 20l-3.6-3.6"/></svg>
      <input id="doc-search" type="search" placeholder="搜索接口、字段、错误码" autocomplete="off" spellcheck="false" aria-label="搜索文档">
      <span class="kbd">/</span>
      <div id="search-results" class="results" hidden></div>
    </div>
    <nav class="toc" id="toc" aria-label="目录">{{.Nav}}</nav>
  </aside>

  <main class="doc-center">
    <article>
      <div class="doc-breadcrumb">
        <span data-doc-i18n="breadcrumbRoot">开发者文档</span>
        <span aria-hidden="true">›</span>
        <span class="doc-breadcrumb-cur">{{.CurLabel}}</span>
      </div>
      {{.Body}}
    </article>
    <footer>
      <span>KeenChat · <span data-doc-i18n="footerTitle">开发者接口中心</span>{{if .Version}} {{.Version}}{{end}}{{if .Updated}} · {{.Updated}}{{end}}</span>
      <span><a href="/">KeenChat 商业首页</a> · <a href="/console/?surface=agent" data-doc-i18n="openConsole">进入工作台</a></span>
      <span style="flex-basis:100%;font-size:11.5px;color:#64748B;" data-doc-i18n="privacyNotice">隐私与统计说明：本公开文档页仅采集匿名访问指标与前端错误诊断以保障服务稳定性，绝不在控制台、登录或收银页启用录屏。</span>
    </footer>
  </main>

  <aside class="onpage-toc" aria-label="本页目录">
    <div class="rtoc-title" data-doc-i18n="onThisPage">本页目录</div>
    <nav class="rtoc-list" id="right-toc">{{.RightTOC}}</nav>
  </aside>
</div>

<button id="to-top" type="button" aria-label="回到顶部"><svg viewBox="0 0 24 24"><path d="M12 19V5M5 12l7-7 7 7"/></svg></button>

<script type="application/json" id="doc-index">{{.Index}}</script>
<script>
(function () {
  'use strict';
  var doc = document;
  var nav = doc.getElementById('toc');
  var article = doc.querySelector('article');
  var input = doc.getElementById('doc-search');
  var results = doc.getElementById('search-results');
  var toTop = doc.getElementById('to-top');

  // 侧栏切换文档时保留独立文档路由，点击外部或按 Escape 收起菜单。
  var switcher = doc.getElementById('doc-switch-dd');
  doc.addEventListener('click', function (event) {
    if (switcher.open && !switcher.contains(event.target)) switcher.open = false;
  });
  doc.addEventListener('keydown', function (event) {
    if (event.key === 'Escape' && switcher.open) {
      switcher.open = false;
      switcher.querySelector('summary').focus();
    }
  });

  function esc(s) {
    return String(s).replace(/[&<>"]/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c];
    });
  }

  /* ----- reading position: highlight the section the reader is in (both left nav & right TOC) ----- */
  var rtoc = doc.getElementById('right-toc');
  var navLinks = nav ? Array.prototype.slice.call(nav.querySelectorAll('a[href^="#"]')) : [];
  var rtocLinks = rtoc ? Array.prototype.slice.call(rtoc.querySelectorAll('a[href^="#"]')) : [];
  var linkById = {}, rightById = {};
  rtocLinks.forEach(function (a) { rightById[a.getAttribute('href').slice(1)] = a; });
  navLinks.forEach(function (a) { linkById[a.getAttribute('href').slice(1)] = a; });
  var heads = article ? Array.prototype.slice.call(article.querySelectorAll('h2[id],h3[id]')) : [];
  var activeId = '', ticking = false;

  // Only move the overflowing pane, and only enough to reveal an offscreen link.
  function reveal(pane, link) {
    if (!pane || !link || !link.getClientRects().length) return;
    var box = pane.getBoundingClientRect(), row = link.getBoundingClientRect();
    if (row.top < box.top) pane.scrollTop += Math.floor(row.top - box.top);
    else if (row.bottom > box.bottom) pane.scrollTop += Math.ceil(row.bottom - box.bottom);
  }

  function setActive(id) {
    if (id === activeId || !nav) return;
    [linkById, rightById].forEach(function (links) {
      if (links[activeId]) {
        links[activeId].classList.remove('is-active');
        links[activeId].removeAttribute('aria-current');
      }
      if (links[id]) {
        links[id].classList.add('is-active');
        links[id].setAttribute('aria-current', 'location');
      }
    });
    activeId = id;
    var link = linkById[id];
    if (link && link.closest('.is-collapsed')) {
      var group = link.closest('.nav-group');
      if (link.classList.contains('lv3') && doc.getElementById(id).matches(':target')) {
        group.classList.remove('is-collapsed');
        group.querySelector('.nav-fold').setAttribute('aria-expanded', 'true');
      } else {
        link = group.querySelector('.lv2');
      }
    }
    reveal(nav, link);
    if (rtoc) reveal(rtoc.parentElement, rightById[id]);
  }

  /* ----- 6 语种文档顶栏与目录界面同步 ----- */
  var DOC_I18N = {
    zh: { brandSub: '· 开发者文档', openConsole: '进入工作台', breadcrumbRoot: '开发者文档', onThisPage: '本页目录', footerTitle: '开发者接口中心', searchPh: '搜索接口、字段、错误码', privacyNotice: '隐私与统计说明：本公开文档页仅采集匿名访问指标与前端错误诊断以保障服务稳定性，绝不在控制台、登录或收银页启用录屏。' },
    en: { brandSub: '· Developer Docs', openConsole: 'Workspace', breadcrumbRoot: 'Developer Docs', onThisPage: 'On This Page', footerTitle: 'Developer API Center', searchPh: 'Search endpoints, fields, error codes...', privacyNotice: 'Privacy & Analytics: This public documentation collects anonymized traffic metrics and error diagnostics only; session replay is never enabled on consoles or checkouts.' },
    es: { brandSub: '· Documentación API', openConsole: 'Abrir Consola', breadcrumbRoot: 'Documentación', onThisPage: 'En Esta Página', footerTitle: 'Centro de API', searchPh: 'Buscar endpoints, campos o errores...', privacyNotice: 'Privacidad y analítica: Esta documentación pública solo recopila métricas anónimas de diagnóstico para estabilidad del servicio.' },
    ja: { brandSub: '· 開発者ドキュメント', openConsole: 'ワークベンチへ', breadcrumbRoot: '開発者ドキュメント', onThisPage: 'このページの目次', footerTitle: '開発者 API センター', searchPh: 'API・フィールド・エラーコードを検索...', privacyNotice: 'プライバシーと計測：本公開ドキュメントは安定運用のための匿名アクセス計測のみを行います。' },
    ko: { brandSub: '· 개발자 문서', openConsole: '워크벤치 열기', breadcrumbRoot: '개발자 문서', onThisPage: '페이지 목차', footerTitle: '개발자 API 센터', searchPh: 'API, 필드, 오류 코드 검색...', privacyNotice: '개인정보 및 통계: 본 공개 문서는 서비스 안정성을 위한 익명 진단 지표만 수집합니다.' },
    pt: { brandSub: '· Documentação API', openConsole: 'Abrir Bancada', breadcrumbRoot: 'Documentação', onThisPage: 'Nesta Página', footerTitle: 'Central de API', searchPh: 'Pesquisar endpoints, campos ou erros...', privacyNotice: 'Privacidade e análise: Esta documentação pública coleta apenas métricas anônimas para estabilidade do serviço.' }
  };
  var DOC_FLAGS = {
    zh: '<svg class="ks-lang-flag" viewBox="0 0 24 18"><rect width="24" height="18" fill="#DE2910"/><polygon points="5,3 5.7,5.2 8,5.2 6.1,6.5 6.8,8.7 5,7.3 3.2,8.7 3.9,6.5 2,5.2 4.3,5.2" fill="#FFDE00"/><circle cx="9.8" cy="2.6" r=".8" fill="#FFDE00"/><circle cx="11.2" cy="4.4" r=".8" fill="#FFDE00"/><circle cx="11.2" cy="6.8" r=".8" fill="#FFDE00"/><circle cx="9.8" cy="8.6" r=".8" fill="#FFDE00"/></svg>',
    en: '<svg class="ks-lang-flag" viewBox="0 0 24 18"><rect width="24" height="18" fill="#fff"/><path d="M0 1h24M0 4h24M0 7h24M0 10h24M0 13h24M0 16h24" stroke="#B22234" stroke-width="1.6"/><rect width="10.5" height="9.6" fill="#3C3B6E"/><g fill="#fff"><circle cx="2.2" cy="2.2" r=".6"/><circle cx="5.2" cy="2.2" r=".6"/><circle cx="8.2" cy="2.2" r=".6"/><circle cx="3.7" cy="4.8" r=".6"/><circle cx="6.7" cy="4.8" r=".6"/><circle cx="2.2" cy="7.4" r=".6"/><circle cx="5.2" cy="7.4" r=".6"/><circle cx="8.2" cy="7.4" r=".6"/></g></svg>',
    es: '<svg class="ks-lang-flag" viewBox="0 0 24 18"><rect width="24" height="18" fill="#AA151B"/><rect y="4.5" width="24" height="9" fill="#F1BF00"/></svg>',
    ja: '<svg class="ks-lang-flag" viewBox="0 0 24 18"><rect width="24" height="18" fill="#fff"/><circle cx="12" cy="9" r="4.6" fill="#BC002D"/></svg>',
    ko: '<svg class="ks-lang-flag" viewBox="0 0 24 18"><rect width="24" height="18" fill="#fff"/><path d="M12 4.6a4.4 4.4 0 0 1 0 8.8 2.2 2.2 0 0 1 0-4.4 2.2 2.2 0 0 0 0-4.4z" fill="#CD2E3A"/><path d="M12 13.4a4.4 4.4 0 0 1 0-8.8 2.2 2.2 0 0 1 0 4.4 2.2 2.2 0 0 0 0 4.4z" fill="#0047A0"/></svg>',
    pt: '<svg class="ks-lang-flag" viewBox="0 0 24 18"><rect width="24" height="18" fill="#009B3A"/><polygon points="12,2.2 21.2,9 12,15.8 2.8,9" fill="#FFDF00"/><circle cx="12" cy="9" r="3.4" fill="#002776"/></svg>'
  };
  var DOC_LANG_LABELS = { zh: '简体中文', en: 'English', es: 'Español', ja: '日本語', ko: '한국어', pt: 'Português' };
  var langDd = doc.getElementById('docs-lang-dd');
  var langFlagEl = doc.getElementById('docs-lang-flag');
  var langLabelEl = doc.getElementById('docs-lang-label');
  doc.querySelectorAll('#docs-lang-dd [data-flag]').forEach(function (el) {
    var k = el.getAttribute('data-flag');
    if (DOC_FLAGS[k]) el.innerHTML = DOC_FLAGS[k];
  });
  function applyDocChromeLang(lang) {
    var code = DOC_I18N[lang] ? lang : 'zh';
    var dict = DOC_I18N[code];
    var nodes = doc.querySelectorAll('[data-doc-i18n]');
    for (var k = 0; k < nodes.length; k++) {
      var key = nodes[k].getAttribute('data-doc-i18n');
      if (dict[key]) nodes[k].textContent = dict[key];
    }
    if (input && dict.searchPh) input.placeholder = dict.searchPh;
    if (langFlagEl) langFlagEl.innerHTML = DOC_FLAGS[code] || DOC_FLAGS.zh;
    if (langLabelEl) langLabelEl.textContent = DOC_LANG_LABELS[code] || '简体中文';
    doc.querySelectorAll('#docs-lang-dd .ks-lang-item').forEach(function (btn) {
      btn.classList.toggle('is-active', btn.getAttribute('data-lang') === code);
    });
  }
  (function initDocLang() {
    var qp = '';
    try { qp = (new URLSearchParams(location.search).get('lang') || '').toLowerCase().split('-')[0]; } catch (e) {}
    var saved = '';
    try { saved = (localStorage.getItem('tongyu.site.lang') || '').toLowerCase().split('-')[0]; } catch (e) {}
    var initLang = DOC_I18N[qp] ? qp : (DOC_I18N[saved] ? saved : 'zh');
    applyDocChromeLang(initLang);
    if (langDd) {
      langDd.querySelectorAll('.ks-lang-item').forEach(function (btn) {
        btn.addEventListener('click', function () {
          var next = btn.getAttribute('data-lang') || 'zh';
          try { localStorage.setItem('tongyu.site.lang', next); } catch (e) {}
          applyDocChromeLang(next);
          langDd.removeAttribute('open');
        });
      });
      doc.addEventListener('click', function (ev) {
        if (langDd.hasAttribute('open') && !langDd.contains(ev.target)) langDd.removeAttribute('open');
      });
      doc.addEventListener('keydown', function (ev) {
        if (ev.key === 'Escape') langDd.removeAttribute('open');
      });
    }
  })();

  function spy() {
    ticking = false;
    if (!heads.length) return;
    var current = heads[0];
    for (var i = 0; i < heads.length; i++) {
      if (heads[i].getBoundingClientRect().top <= 92) current = heads[i]; else break;
    }
    // At the end several anchors can share the same clamped scroll position.
    if (window.scrollY + window.innerHeight >= doc.documentElement.scrollHeight - 1) {
      var target = article.querySelector('h2:target,h3:target');
      if (target && target.getBoundingClientRect().top >= 69) current = target;
      else if (window.scrollY > 0) current = heads[heads.length - 1];
    }
    setActive(current.id);
  }

  function onScroll() {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(spy);
  }
  window.addEventListener('scroll', onScroll, { passive: true });
  window.addEventListener('resize', onScroll);
  window.addEventListener('hashchange', onScroll);
  spy();

  if (toTop) {
    window.addEventListener('scroll', function () {
      toTop.classList.toggle('show', window.scrollY > 640);
    }, { passive: true });
    toTop.addEventListener('click', function () {
      window.scrollTo({ top: 0, behavior: 'smooth' });
    });
  }

  /* ----- collapsible nav groups ----- */
  if (nav) {
    nav.addEventListener('click', function (e) {
      var btn = e.target.closest ? e.target.closest('.nav-fold') : null;
      if (!btn) return;
      var group = btn.closest('.nav-group');
      var collapsed = group.classList.toggle('is-collapsed');
      btn.setAttribute('aria-expanded', collapsed ? 'false' : 'true');
    });
  }

  /* ----- language tabs inside a sample block ----- */
  // The cURL / JavaScript / Python / Go snippets are generated from the same
  // parsed request, so switching a tab never changes what is being called.
  doc.addEventListener('click', function (e) {
    var tab = e.target.closest ? e.target.closest('.code-tab') : null;
    if (!tab) return;
    var block = tab.closest('.code');
    if (!block) return;
    var key = tab.getAttribute('data-tab');
    var tabs = block.querySelectorAll('.code-tab');
    for (var i = 0; i < tabs.length; i++) {
      var on = tabs[i] === tab;
      tabs[i].classList.toggle('is-on', on);
      tabs[i].setAttribute('aria-selected', on ? 'true' : 'false');
    }
    var panels = block.querySelectorAll('pre[data-panel]');
    for (var j = 0; j < panels.length; j++) {
      panels[j].hidden = panels[j].getAttribute('data-panel') !== key;
    }
  });

  /* ----- copy buttons ----- */
  function legacyCopy(text) {
    var ta = doc.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.position = 'fixed';
    ta.style.top = '-2000px';
    doc.body.appendChild(ta);
    ta.select();
    var ok = false;
    try { ok = doc.execCommand('copy'); } catch (err) { ok = false; }
    doc.body.removeChild(ta);
    return ok;
  }

  function copyText(text) {
    if (navigator.clipboard && window.isSecureContext) {
      return navigator.clipboard.writeText(text).then(function () { return true; },
        function () { return legacyCopy(text); });
    }
    return Promise.resolve(legacyCopy(text));
  }

  doc.addEventListener('click', function (e) {
    var btn = e.target.closest ? e.target.closest('.code-copy') : null;
    if (!btn) return;
    var block = btn.closest('.code');
    // Copy what the reader is looking at, not whichever panel happens to be first.
    var code = block ? (block.querySelector('pre[data-panel]:not([hidden]) code') || block.querySelector('code')) : null;
    copyText(code ? code.textContent : '').then(function (ok) {
      btn.textContent = ok ? '已复制' : '复制失败';
      btn.classList.toggle('is-done', ok);
      setTimeout(function () {
        btn.textContent = '复制';
        btn.classList.remove('is-done');
      }, 1400);
    });
  });

  /* ----- search over the rendered blocks ----- */
  var INDEX = [];
  try {
    var raw = doc.getElementById('doc-index');
    INDEX = raw ? JSON.parse(raw.textContent || '[]') : [];
  } catch (err) { INDEX = []; }

  function mark(text, q) {
    var lower = text.toLowerCase(), out = '', at = 0, idx;
    while ((idx = lower.indexOf(q, at)) >= 0) {
      out += esc(text.slice(at, idx)) + '<mark>' + esc(text.slice(idx, idx + q.length)) + '</mark>';
      at = idx + q.length;
    }
    return out + esc(text.slice(at));
  }

  function runSearch(q) {
    if (!results) return;
    q = q.trim().toLowerCase();
    if (!q) { results.hidden = true; results.innerHTML = ''; return; }
    var hits = [], seen = {};
    for (var i = 0; i < INDEX.length && hits.length < 40; i++) {
      var item = INDEX[i];
      if (!item || !item.t) continue;
      var pos = item.t.toLowerCase().indexOf(q);
      if (pos < 0) continue;
      var key = item.id + '|' + item.t.slice(0, 32);
      if (seen[key]) continue;
      seen[key] = 1;
      hits.push(item);
    }
    if (!hits.length) {
      results.innerHTML = '<div class="no-hit">没有匹配「' + esc(q) + '」的内容</div>';
      results.hidden = false;
      return;
    }
    results.innerHTML = hits.map(function (item) {
      var sec = item.s ? '<span class="hit-sec">' + esc(item.s) + '</span>' : '';
      var kind = item.k ? '<span class="hit-kind">' + esc(item.k) + '</span>' : '';
      return '<a class="hit" href="#' + esc(item.id) + '"><span class="hit-top">' + sec + kind +
        '</span><span class="hit-text">' + mark(item.t, q) + '</span></a>';
    }).join('');
    results.hidden = false;
  }

  if (input) {
    var timer = 0;
    input.addEventListener('input', function () {
      clearTimeout(timer);
      timer = setTimeout(function () { runSearch(input.value); }, 70);
    });
    input.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') {
        var first = results ? results.querySelector('.hit') : null;
        if (first) {
          e.preventDefault();
          first.click();
          results.hidden = true;
          input.blur();
        }
      } else if (e.key === 'Escape') {
        input.value = '';
        runSearch('');
        input.blur();
      }
    });
    input.addEventListener('focus', function () {
      if (input.value.trim()) runSearch(input.value);
    });
  }

  doc.addEventListener('click', function (e) {
    if (!results || results.hidden) return;
    if (input && input.contains(e.target)) return;
    results.hidden = true;
  });

  doc.addEventListener('keydown', function (e) {
    if (e.key !== '/' || e.metaKey || e.ctrlKey || e.altKey) return;
    var el = doc.activeElement;
    var typing = el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.isContentEditable);
    if (typing) return;
    e.preventDefault();
    if (input) { input.focus(); input.select(); }
  });

  /* ----- request runner for HTTP samples ----- */
  function field(label, el) {
    var wrap = doc.createElement('div');
    wrap.className = 'try-field';
    var span = doc.createElement('span');
    span.textContent = label;
    wrap.appendChild(span);
    wrap.appendChild(el);
    return wrap;
  }

  function parseRequest(text) {
    var lines = text.replace(/\r/g, '').split('\n');
    var req = { method: 'GET', path: '', headers: {}, body: null };
    var i = 0, m;
    for (; i < lines.length; i++) {
      var t = lines[i].trim();
      if (!t) continue;
      m = t.match(/^(GET|POST|PUT|PATCH|DELETE)\s+(\S+)/);
      if (m) { req.method = m[1]; req.path = m[2]; i++; break; }
    }
    for (; i < lines.length; i++) {
      var line = lines[i], tr = line.trim();
      if (!tr) {
        if (lines.slice(i + 1).join('').trim()) { req.body = lines.slice(i + 1).join('\n').trim(); }
        break;
      }
      if (tr.charAt(0) === '{' || tr.charAt(0) === '[') { req.body = lines.slice(i).join('\n').trim(); break; }
      var ci = tr.indexOf(':');
      if (ci > 0) { req.headers[tr.slice(0, ci).trim()] = tr.slice(ci + 1).trim(); }
    }
    return req;
  }

  /* ----- query string helpers ----- */
  function decodeSafe(s) {
    try { return decodeURIComponent(s.replace(/\+/g, ' ')); } catch (err) { return s; }
  }

  // Keep angle brackets and braces intact so "<conversationId>" style
  // placeholders stay readable while the request is being assembled.
  function encParam(s) {
    return String(s).replace(/&/g, '%26').replace(/#/g, '%23').replace(/\s/g, '%20');
  }

  function firstPath(text) {
    var lines = String(text).replace(/\r/g, '').split('\n');
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].trim().match(/^(GET|POST|PUT|PATCH|DELETE)\s+(\S+)/);
      if (m) return m[2];
    }
    return '';
  }

  function splitQuery(path) {
    var qi = path.indexOf('?');
    if (qi < 0) return { base: path, params: [] };
    var params = [];
    path.slice(qi + 1).split('&').forEach(function (pair) {
      if (!pair) return;
      var eq = pair.indexOf('=');
      if (eq < 0) { params.push({ name: decodeSafe(pair), value: '' }); return; }
      params.push({ name: decodeSafe(pair.slice(0, eq)), value: decodeSafe(pair.slice(eq + 1)) });
    });
    return { base: path.slice(0, qi), params: params };
  }

  function buildPath(base, params) {
    var parts = [];
    params.forEach(function (p) {
      if (!p.name) return;
      parts.push(encParam(p.name) + (p.value === '' ? '' : '=' + encParam(p.value)));
    });
    return parts.length ? base + '?' + parts.join('&') : base;
  }

  // buildParams is a key/value editor bound to the request text: editing a row
  // rewrites the request line, and editing the request text rebuilds the rows.
  // Both views therefore describe the same request.
  function buildParams(reqEl) {
    var box = doc.createElement('div');
    box.className = 'try-params';

    var head = doc.createElement('div');
    head.className = 'try-params-head';
    var label = doc.createElement('span');
    label.textContent = '查询参数';
    var add = doc.createElement('button');
    add.type = 'button';
    add.className = 'code-btn try-add';
    add.textContent = '添加参数';
    head.appendChild(label);
    head.appendChild(add);

    var rows = doc.createElement('div');
    rows.className = 'try-param-rows';
    box.appendChild(head);
    box.appendChild(rows);

    var syncing = false;

    function currentParams() {
      var out = [];
      var nodes = rows.querySelectorAll('.try-param');
      for (var i = 0; i < nodes.length; i++) {
        var inputs = nodes[i].querySelectorAll('input');
        out.push({ name: inputs[0].value.trim(), value: inputs[1].value.trim() });
      }
      return out;
    }

    function syncToText() {
      if (syncing) return;
      syncing = true;
      var lines = reqEl.value.replace(/\r/g, '').split('\n');
      for (var i = 0; i < lines.length; i++) {
        var m = lines[i].match(/^(\s*)(GET|POST|PUT|PATCH|DELETE)\s+(\S+)(.*)$/);
        if (!m) continue;
        lines[i] = m[1] + m[2] + ' ' + buildPath(splitQuery(m[3]).base, currentParams()) + m[4];
        break;
      }
      reqEl.value = lines.join('\n');
      syncing = false;
    }

    function rowFor(param) {
      var row = doc.createElement('div');
      row.className = 'try-param';

      var name = doc.createElement('input');
      name.className = 'try-in';
      name.placeholder = '名称';
      name.value = param.name;

      var value = doc.createElement('input');
      value.className = 'try-in';
      value.placeholder = '值';
      value.value = param.value;

      var del = doc.createElement('button');
      del.type = 'button';
      del.className = 'try-del';
      del.setAttribute('aria-label', '删除该参数');
      del.textContent = '×';

      name.addEventListener('input', syncToText);
      value.addEventListener('input', syncToText);
      del.addEventListener('click', function () {
        rows.removeChild(row);
        syncToText();
      });

      row.appendChild(name);
      row.appendChild(value);
      row.appendChild(del);
      return row;
    }

    function rebuild() {
      var parsed = splitQuery(firstPath(reqEl.value));
      rows.innerHTML = '';
      parsed.params.forEach(function (p) { rows.appendChild(rowFor(p)); });
    }

    add.addEventListener('click', function () {
      var row = rowFor({ name: '', value: '' });
      rows.appendChild(row);
      row.querySelector('input').focus();
    });

    var timer = 0;
    reqEl.addEventListener('input', function () {
      if (syncing) return;
      clearTimeout(timer);
      timer = setTimeout(rebuild, 160);
    });

    rebuild();
    return box;
  }

  function showResponse(out, res, text, ms) {
    out.innerHTML = '';
    var head = doc.createElement('div');
    head.className = 'try-status';
    var pill = doc.createElement('span');
    pill.className = 'st ' + (res.ok ? 'st-ok' : 'st-err');
    pill.textContent = res.status + ' ' + (res.statusText || '');
    var meta = doc.createElement('span');
    meta.className = 'try-ms';
    meta.textContent = ms + ' ms';
    head.appendChild(pill);
    head.appendChild(meta);
    out.appendChild(head);

    var pre = doc.createElement('pre');
    pre.className = 'try-body';
    var code = doc.createElement('code');
    var pretty = text;
    try { pretty = JSON.stringify(JSON.parse(text), null, 2); } catch (err) { pretty = text; }
    code.textContent = pretty || '(空响应)';
    pre.appendChild(code);
    out.appendChild(pre);
  }

  function runTry(base, key, text, out, btn) {
    var req = parseRequest(text);
    if (!req.path) { out.textContent = '没有找到请求行，请保留形如 GET /api/v1/open/me 的首行。'; return; }
    var headers = {};
    Object.keys(req.headers).forEach(function (name) {
      var value = req.headers[name];
      if (value.indexOf('<') >= 0) {
        if (/^x-keenchat-key$/i.test(name) && key) value = key;
        else if (/^authorization$/i.test(name) && key) value = 'Bearer ' + key;
        else return;
      }
      headers[name] = value;
    });
    var init = { method: req.method, headers: headers };
    if (req.body && req.method !== 'GET') init.body = req.body;
    var url = (base || location.origin).replace(/\/+$/, '') + req.path;

    var isZhDoc = (doc.documentElement.lang || 'zh').indexOf('zh') === 0;
    btn.disabled = true;
    btn.textContent = isZhDoc ? '请求中…' : 'Sending...';
    out.textContent = '';
    var started = performance.now();
    fetch(url, init).then(function (res) {
      return res.text().then(function (body) {
        return { res: res, body: body };
      });
    }).then(function (r) {
      showResponse(out, r.res, r.body, Math.round(performance.now() - started));
    }).catch(function (err) {
      out.textContent = (isZhDoc ? '请求失败：' : 'Request failed: ') + err.message;
    }).then(function () {
      btn.disabled = false;
      btn.textContent = isZhDoc ? '发送请求' : 'Send Request';
    });
  }

  function buildTryPanel(block) {
    var panel = doc.createElement('div');
    panel.className = 'try-panel';

    var base = doc.createElement('input');
    base.className = 'try-in';
    // A copy opened straight from disk has no origin worth calling.
    base.value = location.protocol === 'file:' ? '' : location.origin;
    base.placeholder = 'https://chat.example.com';
    base.setAttribute('aria-label', '基础地址');

    var key = doc.createElement('input');
    key.className = 'try-in';
    key.placeholder = 'X-KeenChat-Key 或 Bearer 令牌';
    key.setAttribute('aria-label', '密钥');

    var row = doc.createElement('div');
    row.className = 'try-row';
    row.appendChild(field('基础地址', base));
    row.appendChild(field('密钥', key));

    var req = doc.createElement('textarea');
    req.className = 'try-req';
    req.spellcheck = false;
    // Always seed the runner from the raw HTTP panel, even when the reader has
    // switched the block to a generated snippet.
    var code = block.querySelector('pre[data-panel="http"] code') || block.querySelector('code');
    req.value = code ? code.textContent : '';

    var params = buildParams(req);

    var out = doc.createElement('div');
    out.className = 'try-out';

    var send = doc.createElement('button');
    send.type = 'button';
    send.className = 'code-btn try-send';
    send.textContent = '发送请求';
    send.addEventListener('click', function () { runTry(base.value, key.value, req.value, out, send); });

    var hint = doc.createElement('span');
    hint.className = 'try-hint';
    hint.textContent = '请求发往当前实例，写操作会真实生效';

    var foot = doc.createElement('div');
    foot.className = 'try-foot';
    foot.appendChild(send);
    foot.appendChild(hint);

    panel.appendChild(row);
    panel.appendChild(params);
    panel.appendChild(field('请求', req));
    panel.appendChild(foot);
    panel.appendChild(out);
    return panel;
  }

  doc.addEventListener('click', function (e) {
    var btn = e.target.closest ? e.target.closest('.code-try') : null;
    if (!btn) return;
    var block = btn.closest('.code');
    if (!block) return;
    var panel = block.querySelector('.try-panel');
    if (panel) { panel.hidden = !panel.hidden; return; }
    block.appendChild(buildTryPanel(block));
  });
})();
</script>
</body>
</html>`))
