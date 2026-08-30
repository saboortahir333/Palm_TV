@extends('layouts.public')

@section('title', 'Privacy Policy — ' . config('app.name', 'Palm TV'))
@section('meta_description', 'Privacy Policy for the Palm TV Android streaming application.')

@section('content')
@php $updated = 'August 22, 2026'; @endphp

<section class="hero">
    <div class="eyebrow">Legal</div>
    <h1>Privacy Policy</h1>
    <p class="lead">
        This policy explains what {{ config('app.name', 'Palm TV') }} collects, why we collect it, and the choices you have.
    </p>
    <div class="meta-row">
        <span class="meta-pill">Last updated: {{ $updated }}</span>
    </div>
</section>

<article class="content-card">
    <h2>1. Introduction</h2>
    <p>
        {{ config('app.name', 'Palm TV') }} (“we”, “our”, or “us”) operates the mobile application and related API services.
        This Privacy Policy describes how we handle personal information when you use the App.
    </p>

    <h2>2. Information we collect</h2>
    <p>Depending on how you use the App, we may collect:</p>
    <ul>
        <li><strong>Account information:</strong> name, email address, and password (stored in hashed form).</li>
        <li><strong>App activity:</strong> favorites, watch history, and playback position for continue watching.</li>
        <li><strong>Device &amp; notifications:</strong> push notification token (FCM) for service-related alerts.</li>
        <li><strong>Preferences:</strong> theme and video quality settings stored on your device.</li>
        <li><strong>Offline downloads:</strong> downloaded files and metadata stored locally on your device.</li>
        <li><strong>Advertising data:</strong> Google AdMob may collect or use device/advertising identifiers to serve and measure ads, subject to Google’s policies and your device settings.</li>
    </ul>

    <h2>3. How we use information</h2>
    <ul>
        <li>Create and manage your account, including login and password reset</li>
        <li>Provide streaming, search, favorites, continue watching, and downloads</li>
        <li>Deliver push notifications related to the App and your account</li>
        <li>Display and measure advertisements through Google AdMob</li>
        <li>Operate, secure, and improve the service</li>
        <li>Respond to support requests</li>
    </ul>

    <h2>4. How we share information</h2>
    <p>We do not sell your personal information. We may share data with service providers that help us run the App, such as:</p>
    <ul>
        <li>Hosting and API infrastructure</li>
        <li>Firebase Cloud Messaging for push delivery</li>
        <li>Google AdMob for advertising</li>
    </ul>
    <p>
        We may also disclose information if required by law or to protect the rights, safety, and security of users and the public.
    </p>

    <h2>5. Data retention</h2>
    <p>
        We retain account and activity data while your account is active and as needed to provide the service.
        You may request account deletion — see our <a href="{{ route('delete-account') }}">Delete Account</a> page.
        Offline downloads remain on your device until you remove them.
    </p>

    <h2>6. Security</h2>
    <p>
        We use industry-standard practices including HTTPS in transit, hashed passwords, and secure token storage on device.
        No method of transmission or storage is 100% secure.
    </p>

    <h2>7. Your choices</h2>
    <ul>
        <li>Update account details in the App where available</li>
        <li>Disable push notifications in device settings</li>
        <li>Reset advertising ID or limit ad personalization in Android settings</li>
        <li>Delete offline downloads from the App or device storage</li>
        <li>Request access to or deletion of personal data by emailing us</li>
    </ul>

    <h2>8. Children’s privacy</h2>
    <p>
        The App is not directed to children under 13, and we do not knowingly collect personal information from children under 13.
        Contact us if you believe a child has provided personal information so we can delete it.
    </p>

    <h2>9. International users</h2>
    <p>
        If you access the App from outside the country where our servers operate, your information may be processed in that location.
    </p>

    <h2>10. Changes</h2>
    <p>
        We may update this Privacy Policy from time to time. The “Last updated” date above reflects the latest revision.
        Continued use after changes means you accept the updated policy.
    </p>

    <h2>11. Contact</h2>
    <p>
        Privacy questions or data requests:
        <a href="mailto:{{ config('palm.support_email') }}">{{ config('palm.support_email') }}</a>
        or our <a href="{{ route('contact') }}">Contact page</a>.
    </p>
</article>
@endsection
