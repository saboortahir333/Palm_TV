<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>@yield('title', config('app.name', 'Palm TV'))</title>
    <meta name="description" content="@yield('meta_description', 'Palm TV — stream movies, series, clips, and Live TV.')">
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Outfit:wght@400;500;600;700;800&family=Source+Serif+4:opsz,wght@8..60,400;8..60,600&display=swap" rel="stylesheet">
    <style>
        :root {
            --bg: #050608;
            --bg-elevated: #0e1117;
            --surface: rgba(20, 24, 31, 0.72);
            --surface-solid: #14181f;
            --text: #f3f4f6;
            --muted: #9ca3af;
            --muted-soft: #6b7280;
            --accent: #e50914;
            --accent-soft: rgba(229, 9, 20, 0.14);
            --border: rgba(255, 255, 255, 0.08);
            --link: #93c5fd;
            --radius: 16px;
            --shadow: 0 24px 80px rgba(0, 0, 0, 0.45);
            --max: 920px;
        }

        * { box-sizing: border-box; }

        html { scroll-behavior: smooth; }

        body {
            margin: 0;
            min-height: 100vh;
            font-family: 'Outfit', system-ui, -apple-system, sans-serif;
            color: var(--text);
            background:
                radial-gradient(900px 500px at 8% -8%, rgba(229, 9, 20, 0.18), transparent 55%),
                radial-gradient(700px 420px at 92% 0%, rgba(59, 130, 246, 0.12), transparent 50%),
                linear-gradient(180deg, #0a0d12 0%, var(--bg) 42%, #07090d 100%);
            line-height: 1.65;
        }

        a { color: var(--link); text-decoration: none; }
        a:hover { text-decoration: underline; }

        .site-header {
            position: sticky;
            top: 0;
            z-index: 50;
            backdrop-filter: blur(18px);
            background: rgba(5, 6, 8, 0.72);
            border-bottom: 1px solid var(--border);
        }

        .header-inner,
        .page-shell,
        .site-footer-inner {
            width: min(var(--max), calc(100% - 32px));
            margin: 0 auto;
        }

        .header-inner {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 16px;
            padding: 16px 0;
        }

        .brand-lockup {
            display: flex;
            align-items: center;
            gap: 12px;
            color: var(--text);
            text-decoration: none;
        }

        .brand-lockup:hover { text-decoration: none; }

        .brand-mark {
            width: 42px;
            height: 42px;
            border-radius: 12px;
            display: grid;
            place-items: center;
            background: linear-gradient(145deg, #ff1a24, #b10610);
            box-shadow: 0 10px 30px rgba(229, 9, 20, 0.35);
            font-weight: 800;
            font-size: 0.95rem;
            letter-spacing: -0.04em;
        }

        .brand-copy strong {
            display: block;
            font-size: 1.05rem;
            letter-spacing: -0.02em;
        }

        .brand-copy span {
            display: block;
            font-size: 0.78rem;
            color: var(--muted);
        }

        .site-nav {
            display: flex;
            flex-wrap: wrap;
            gap: 8px;
            justify-content: flex-end;
        }

        .site-nav a {
            padding: 8px 14px;
            border-radius: 999px;
            color: var(--muted);
            font-size: 0.92rem;
            font-weight: 500;
            text-decoration: none;
            border: 1px solid transparent;
            transition: color 0.2s, background 0.2s, border-color 0.2s;
        }

        .site-nav a:hover,
        .site-nav a.is-active {
            color: var(--text);
            background: rgba(255, 255, 255, 0.05);
            border-color: var(--border);
            text-decoration: none;
        }

        .page-shell { padding: 36px 0 72px; }

        .hero {
            margin-bottom: 28px;
            padding: 28px 28px 24px;
            border-radius: calc(var(--radius) + 4px);
            border: 1px solid var(--border);
            background:
                linear-gradient(135deg, rgba(229, 9, 20, 0.12), transparent 42%),
                linear-gradient(180deg, rgba(255,255,255,0.04), rgba(255,255,255,0.01));
            box-shadow: var(--shadow);
        }

        .eyebrow {
            display: inline-flex;
            align-items: center;
            gap: 8px;
            padding: 6px 12px;
            border-radius: 999px;
            background: var(--accent-soft);
            color: #ffb4b8;
            font-size: 0.78rem;
            font-weight: 600;
            letter-spacing: 0.08em;
            text-transform: uppercase;
            margin-bottom: 14px;
        }

        .hero h1 {
            margin: 0 0 10px;
            font-size: clamp(2rem, 5vw, 3rem);
            line-height: 1.08;
            letter-spacing: -0.03em;
            font-weight: 800;
        }

        .hero .lead {
            margin: 0;
            max-width: 62ch;
            color: var(--muted);
            font-size: 1.05rem;
        }

        .meta-row {
            display: flex;
            flex-wrap: wrap;
            gap: 10px;
            margin-top: 18px;
        }

        .meta-pill {
            padding: 7px 12px;
            border-radius: 999px;
            border: 1px solid var(--border);
            background: rgba(255,255,255,0.03);
            color: var(--muted);
            font-size: 0.86rem;
        }

        .content-card {
            border-radius: var(--radius);
            border: 1px solid var(--border);
            background: var(--surface);
            backdrop-filter: blur(12px);
            padding: 28px 26px;
            box-shadow: var(--shadow);
        }

        .content-card h2 {
            margin: 28px 0 10px;
            font-size: 1.2rem;
            letter-spacing: -0.02em;
        }

        .content-card h2:first-child { margin-top: 0; }

        .content-card p,
        .content-card li {
            color: #d1d5db;
            font-family: 'Source Serif 4', Georgia, serif;
            font-size: 1.03rem;
        }

        .content-card ul,
        .content-card ol {
            padding-left: 1.25rem;
            margin: 10px 0 16px;
        }

        .content-card li { margin-bottom: 8px; }

        .feature-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
            gap: 16px;
            margin: 24px 0 8px;
        }

        .feature-card {
            padding: 18px;
            border-radius: 14px;
            border: 1px solid var(--border);
            background: rgba(255,255,255,0.03);
        }

        .feature-card h3 {
            margin: 0 0 8px;
            font-size: 1rem;
        }

        .feature-card p {
            margin: 0;
            font-size: 0.95rem;
            color: var(--muted);
            font-family: 'Outfit', sans-serif;
        }

        .contact-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));
            gap: 16px;
            margin-top: 8px;
        }

        .contact-card {
            padding: 22px;
            border-radius: 14px;
            border: 1px solid var(--border);
            background: linear-gradient(180deg, rgba(255,255,255,0.04), rgba(255,255,255,0.02));
        }

        .contact-card .label {
            font-size: 0.78rem;
            text-transform: uppercase;
            letter-spacing: 0.08em;
            color: var(--muted-soft);
            margin-bottom: 8px;
        }

        .contact-card .value {
            font-size: 1.05rem;
            font-weight: 600;
        }

        .btn {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            gap: 8px;
            margin-top: 14px;
            padding: 12px 18px;
            border-radius: 999px;
            background: linear-gradient(145deg, #ff1a24, #c50812);
            color: #fff;
            font-weight: 600;
            text-decoration: none;
            box-shadow: 0 12px 30px rgba(229, 9, 20, 0.28);
        }

        .btn:hover { text-decoration: none; filter: brightness(1.05); }

        .site-footer {
            border-top: 1px solid var(--border);
            padding: 28px 0 40px;
            color: var(--muted);
            font-size: 0.92rem;
        }

        .footer-links {
            display: flex;
            flex-wrap: wrap;
            gap: 14px 18px;
            margin-bottom: 14px;
        }

        .footer-links a {
            color: var(--muted);
            text-decoration: none;
        }

        .footer-links a:hover { color: var(--text); text-decoration: none; }

        @media (max-width: 720px) {
            .header-inner { align-items: flex-start; flex-direction: column; }
            .site-nav { justify-content: flex-start; }
            .hero, .content-card { padding: 22px 18px; }
        }
    </style>
    @stack('head')
</head>
<body>
@php
    $appName = config('app.name', 'Palm TV');
    $supportEmail = config('palm.support_email');
    $companyName = config('palm.company_name');
    $currentRoute = Route::currentRouteName();
@endphp

<header class="site-header">
    <div class="header-inner">
        <a class="brand-lockup" href="{{ url('/') }}">
            <div class="brand-mark">PT</div>
            <div class="brand-copy">
                <strong>{{ $appName }}</strong>
                <span>Stream anywhere</span>
            </div>
        </a>
        <nav class="site-nav" aria-label="Legal and support">
            <a href="{{ route('about') }}" @class(['is-active' => $currentRoute === 'about'])>About</a>
            <a href="{{ route('terms') }}" @class(['is-active' => $currentRoute === 'terms'])>Terms</a>
            <a href="{{ route('privacy') }}" @class(['is-active' => $currentRoute === 'privacy'])>Privacy</a>
            <a href="{{ route('contact') }}" @class(['is-active' => $currentRoute === 'contact'])>Contact</a>
        </nav>
    </div>
</header>

<main class="page-shell">
    @yield('content')
</main>

<footer class="site-footer">
    <div class="site-footer-inner">
        <div class="footer-links">
            <a href="{{ route('about') }}">About Us</a>
            <a href="{{ route('terms') }}">Terms of Service</a>
            <a href="{{ route('privacy') }}">Privacy Policy</a>
            <a href="{{ route('contact') }}">Contact Us</a>
            <a href="{{ route('delete-account') }}">Delete Account</a>
        </div>
        <div>&copy; {{ date('Y') }} {{ $appName }}. Operated by {{ $companyName }}. All rights reserved.</div>
    </div>
</footer>
</body>
</html>
