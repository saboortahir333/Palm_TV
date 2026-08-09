<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Privacy Policy — {{ config('app.name', 'Palm TV') }}</title>
    <meta name="description" content="Privacy Policy for {{ config('app.name', 'Palm TV') }} streaming app.">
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

        ul { padding-left: 1.25rem; margin: 8px 0 16px; }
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
    $updated = 'July 30, 2026';
@endphp
<main class="wrap">
    <div class="brand">{{ $appName }}</div>
    <h1>Privacy Policy</h1>
    <p class="meta">Last updated: {{ $updated }}</p>

    <article class="card">
        <h2>1. Introduction</h2>
        <p>
            {{ $appName }} (“we”, “our”, or “us”) operates the {{ $appName }} mobile application
            and related services. This Privacy Policy explains what information we collect,
            how we use it, and the choices available to you.
        </p>

        <h2>2. Information We Collect</h2>
        <p>Depending on how you use the app, we may collect:</p>
        <ul>
            <li><strong>Account information:</strong> name, email address, and password (stored in hashed form).</li>
            <li><strong>App activity:</strong> favorites / My List, watch history, and playback position so you can continue watching.</li>
            <li><strong>Device identifiers for notifications:</strong> a push notification token (FCM) so we can send service-related notifications.</li>
            <li><strong>Preferences stored on your device:</strong> theme and video quality settings.</li>
            <li><strong>Offline downloads:</strong> downloaded video files and related metadata stored locally on your device.</li>
        </ul>
        <p>
            We do not collect precise or approximate location for {{ $appName }},
            and the app does not include advertising SDKs or advertising IDs.
        </p>

        <h2>3. How We Use Information</h2>
        <ul>
            <li>Create and manage your account, including login and password reset</li>
            <li>Provide streaming, search, favorites, continue watching, and downloads</li>
            <li>Send push notifications related to the app and your account</li>
            <li>Operate, secure, and improve the service</li>
            <li>Respond to support requests</li>
        </ul>

        <h2>4. How We Share Information</h2>
        <p>
            We do not sell your personal information. We may process data through service
            providers that help us run {{ $appName }}, such as:
        </p>
        <ul>
            <li>Hosting / server infrastructure for the API and content delivery</li>
            <li>Firebase Cloud Messaging for push notification delivery</li>
        </ul>
        <p>
            We may also disclose information if required by law, or to protect the rights,
            safety, and security of {{ $appName }}, our users, or the public.
        </p>

        <h2>5. Data Retention</h2>
        <p>
            We retain account and activity data for as long as your account remains active
            and as needed to provide the service. You may request deletion of your account
            and associated personal data by contacting us (see Contact below).
            Offline downloads remain on your device until you remove them.
        </p>

        <h2>6. Security</h2>
        <p>
            We use industry-standard practices to protect your information, including
            HTTPS encryption in transit, hashed passwords, and secure token storage on device.
            No method of transmission or storage is 100% secure, and we cannot guarantee absolute security.
        </p>

        <h2>7. Your Choices &amp; Rights</h2>
        <ul>
            <li>Update account details within the app where available</li>
            <li>Disable push notifications in your device settings</li>
            <li>Delete offline downloads from within the app / device storage</li>
            <li>Request access to or deletion of your personal data by emailing us</li>
        </ul>

        <h2>8. Children’s Privacy</h2>
        <p>
            {{ $appName }} is not directed to children under 13, and we do not knowingly
            collect personal information from children under 13. If you believe a child
            has provided us personal information, please contact us so we can delete it.
        </p>

        <h2>9. International Users</h2>
        <p>
            If you access {{ $appName }} from outside the country where our servers are hosted,
            your information may be processed in the country where our infrastructure operates.
        </p>

        <h2>10. Changes to This Policy</h2>
        <p>
            We may update this Privacy Policy from time to time. The “Last updated” date at
            the top of this page will reflect the latest revision. Continued use of the app
            after changes means you accept the updated policy.
        </p>

        <h2>11. Contact Us</h2>
        <p>
            For privacy questions, data access, or deletion requests, contact:
        </p>
        <ul>
            <li>Email: <a href="mailto:{{ $supportEmail }}">{{ $supportEmail }}</a></li>
            <li>App: {{ $appName }}</li>
        </ul>
    </article>

    <p class="footer">&copy; {{ date('Y') }} {{ $appName }}. All rights reserved.</p>
</main>
</body>
</html>
