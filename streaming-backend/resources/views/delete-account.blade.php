<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Delete Account — {{ config('app.name', 'Palm TV') }}</title>
    <meta name="description" content="How to request deletion of your {{ config('app.name', 'Palm TV') }} account and associated data.">
    <style>
        :root {
            --bg: #0b0d10;
            --surface: #14181f;
            --text: #e8eaed;
            --muted: #9aa3af;
            --accent: #e50914;
            --border: #2a303a;
            --link: #7eb6ff;
        }

        * { box-sizing: border-box; }

        body {
            margin: 0;
            font-family: Georgia, "Times New Roman", Times, serif;
            background: radial-gradient(1200px 600px at 10% -10%, #1a222d 0%, var(--bg) 55%);
            color: var(--text);
            line-height: 1.7;
        }

        .wrap {
            max-width: 760px;
            margin: 0 auto;
            padding: 48px 20px 80px;
        }

        .brand {
            font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
            font-size: 0.85rem;
            letter-spacing: 0.14em;
            text-transform: uppercase;
            color: var(--accent);
            margin-bottom: 12px;
        }

        h1 {
            font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
            font-size: clamp(1.75rem, 4vw, 2.35rem);
            font-weight: 700;
            margin: 0 0 8px;
            letter-spacing: -0.02em;
        }

        .meta {
            font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
            color: var(--muted);
            font-size: 0.95rem;
            margin-bottom: 36px;
        }

        .card {
            background: color-mix(in srgb, var(--surface) 88%, transparent);
            border: 1px solid var(--border);
            border-radius: 12px;
            padding: 28px 24px;
        }

        h2 {
            font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
            font-size: 1.15rem;
            margin: 28px 0 10px;
            color: #fff;
        }

        .card > h2:first-child { margin-top: 0; }

        p, li { color: var(--text); font-size: 1.02rem; }

        ul, ol { padding-left: 1.25rem; margin: 8px 0 16px; }
        li { margin-bottom: 6px; }

        a { color: var(--link); }

        .footer {
            font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
            margin-top: 28px;
            color: var(--muted);
            font-size: 0.9rem;
        }
    </style>
</head>
<body>
@php
    $appName = config('app.name', 'Palm TV');
    $supportEmail = 'saboortahir453@gmail.com';
@endphp
<main class="wrap">
    <div class="brand">{{ $appName }}</div>
    <h1>Delete your account</h1>
    <p class="meta">Request deletion of your {{ $appName }} account and associated data</p>

    <article class="card">
        <h2>How to request account deletion</h2>
        <ol>
            <li>Send an email to <a href="mailto:{{ $supportEmail }}?subject={{ rawurlencode($appName . ' Account Deletion Request') }}">{{ $supportEmail }}</a></li>
            <li>Use the subject line: <strong>{{ $appName }} Account Deletion Request</strong></li>
            <li>Include the email address registered with your {{ $appName }} account</li>
            <li>Confirm that you want your account and associated data permanently deleted</li>
        </ol>
        <p>
            We will verify ownership of the account and process your request.
            Account deletion is usually completed within <strong>30 days</strong> of verification.
        </p>

        <h2>Data that will be deleted</h2>
        <ul>
            <li>Account profile (name, email, password hash)</li>
            <li>Authentication tokens</li>
            <li>Favorites / My List</li>
            <li>Watch history and playback position</li>
            <li>Push notification (FCM) token linked to your account</li>
            <li>Subscription linkage on your user record (if any)</li>
        </ul>

        <h2>Data that may be kept</h2>
        <ul>
            <li>
                Limited records required for legal, security, fraud-prevention, or accounting
                obligations (for example, payment/admin records if any exist), retained only as long as required
            </li>
            <li>
                Anonymized or aggregated analytics that can no longer identify you
            </li>
            <li>
                Offline downloads stored on your device — remove these yourself in the app / device storage
            </li>
        </ul>

        <h2>Partial data deletion (without closing the account)</h2>
        <p>
            {{ $appName }} does not currently offer an in-app tool to delete selected data while keeping the account.
            If you need specific data removed without full account deletion, email
            <a href="mailto:{{ $supportEmail }}">{{ $supportEmail }}</a> and describe what you want removed.
            We will review requests case by case.
        </p>

        <h2>Contact</h2>
        <p>
            Privacy / deletion requests:
            <a href="mailto:{{ $supportEmail }}">{{ $supportEmail }}</a><br>
            Privacy Policy: <a href="{{ url('/privacy') }}">{{ url('/privacy') }}</a>
        </p>
    </article>

    <p class="footer">&copy; {{ date('Y') }} {{ $appName }}. All rights reserved.</p>
</main>
</body>
</html>
