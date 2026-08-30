@extends('layouts.public')

@section('title', 'Terms of Service — ' . config('app.name', 'Palm TV'))
@section('meta_description', 'Terms of Service for the Palm TV Android streaming application.')

@section('content')
@php $updated = 'August 22, 2026'; @endphp

<section class="hero">
    <div class="eyebrow">Legal</div>
    <h1>Terms of Service</h1>
    <p class="lead">
        These terms govern your use of the {{ config('app.name', 'Palm TV') }} mobile application and related services.
        By installing or using the app, you agree to these terms.
    </p>
    <div class="meta-row">
        <span class="meta-pill">Last updated: {{ $updated }}</span>
    </div>
</section>

<article class="content-card">
    <h2>1. Acceptance</h2>
    <p>
        These Terms of Service (“Terms”) are a binding agreement between you and
        {{ config('palm.company_name', 'Spy Nigerian News') }} (“we”, “us”, “our”) for use of
        {{ config('app.name', 'Palm TV') }} (the “App”). If you do not agree, do not use the App.
    </p>

    <h2>2. Eligibility</h2>
    <p>
        You must be at least 13 years old to use the App. If you are under the age of majority in your country,
        you may use the App only with permission from a parent or legal guardian.
    </p>

    <h2>3. Your account</h2>
    <ul>
        <li>You are responsible for keeping your login credentials secure.</li>
        <li>You must provide accurate registration information.</li>
        <li>You are responsible for activity that occurs under your account.</li>
        <li>Notify us promptly if you suspect unauthorized access.</li>
    </ul>

    <h2>4. Service description</h2>
    <p>
        {{ config('app.name', 'Palm TV') }} provides access to on-demand video, clips, and live channel listings
        where available. Catalog availability, quality, and features may change over time. We do not guarantee
        uninterrupted access or that specific titles will remain available.
    </p>

    <h2>5. Acceptable use</h2>
    <p>You agree not to:</p>
    <ul>
        <li>Copy, redistribute, or publicly perform content except as permitted in the App.</li>
        <li>Attempt to bypass access controls, scrape streams, or reverse engineer the App.</li>
        <li>Use the App for unlawful purposes or to infringe third-party rights.</li>
        <li>Interfere with servers, networks, or other users’ experience.</li>
    </ul>

    <h2>6. Subscriptions &amp; payments</h2>
    <p>
        If premium or subscription features are offered, additional terms may apply at purchase.
        Fees, billing cycles, and cancellation rules will be shown before you confirm payment.
    </p>

    <h2>7. Advertising</h2>
    <p>
        The App may display advertisements through Google AdMob. Ad serving is subject to Google’s policies
        and your device settings. See our <a href="{{ route('privacy') }}">Privacy Policy</a> for how data may
        be used in connection with ads.
    </p>

    <h2>8. Intellectual property</h2>
    <p>
        The App, branding, and underlying software are owned by us or our licensors. Content available in the App
        may be owned by third parties and is licensed for personal, non-commercial streaming through the App only.
    </p>

    <h2>9. Disclaimer</h2>
    <p>
        The App is provided “as is” and “as available” without warranties of any kind, to the fullest extent
        permitted by law. We do not warrant error-free operation or compatibility with every device.
    </p>

    <h2>10. Limitation of liability</h2>
    <p>
        To the maximum extent permitted by law, we are not liable for indirect, incidental, special, or
        consequential damages arising from your use of the App. Our total liability for any claim relating
        to the App will not exceed the amount you paid us in the twelve months before the claim, or USD $50
        if you paid nothing.
    </p>

    <h2>11. Termination</h2>
    <p>
        You may stop using the App at any time. We may suspend or terminate access if you violate these Terms
        or if required for legal, security, or operational reasons. Account deletion instructions are on our
        <a href="{{ route('delete-account') }}">Delete Account</a> page.
    </p>

    <h2>12. Changes</h2>
    <p>
        We may update these Terms from time to time. The “Last updated” date above reflects the latest version.
        Continued use after changes means you accept the updated Terms.
    </p>

    <h2>13. Contact</h2>
    <p>
        Questions about these Terms:
        <a href="mailto:{{ config('palm.support_email') }}">{{ config('palm.support_email') }}</a>
        or our <a href="{{ route('contact') }}">Contact page</a>.
    </p>
</article>
@endsection
