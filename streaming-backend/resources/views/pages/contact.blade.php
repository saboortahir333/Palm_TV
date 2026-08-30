@extends('layouts.public')

@section('title', 'Contact Us — ' . config('app.name', 'Palm TV'))
@section('meta_description', 'Contact Palm TV support for help, feedback, privacy requests, and account issues.')

@section('content')
<section class="hero">
    <div class="eyebrow">Support</div>
    <h1>Contact us</h1>
    <p class="lead">
        Need help with playback, your account, privacy, or the Play Store listing?
        Reach our team using the channels below — we aim to respond within 2–3 business days.
    </p>
</section>

<article class="content-card">
    <div class="contact-grid">
        <div class="contact-card">
            <div class="label">General support</div>
            <div class="value">{{ config('palm.support_email') }}</div>
            <p>App issues, login problems, playback, downloads, and general questions.</p>
            <a class="btn" href="mailto:{{ config('palm.support_email') }}?subject={{ rawurlencode(config('app.name', 'Palm TV') . ' Support') }}">Email support</a>
        </div>

        <div class="contact-card">
            <div class="label">Privacy &amp; data</div>
            <div class="value">Privacy requests</div>
            <p>Data access, correction, or deletion requests under our Privacy Policy.</p>
            <a class="btn" href="mailto:{{ config('palm.support_email') }}?subject={{ rawurlencode(config('app.name', 'Palm TV') . ' Privacy Request') }}">Privacy email</a>
        </div>

        <div class="contact-card">
            <div class="label">Account deletion</div>
            <div class="value">Delete my account</div>
            <p>Follow the steps on our dedicated account deletion page.</p>
            <a class="btn" href="{{ route('delete-account') }}">Delete account guide</a>
        </div>
    </div>

    <h2>Before you write</h2>
    <ul>
        <li>Include the email address registered with your {{ config('app.name', 'Palm TV') }} account.</li>
        <li>Describe the device model and Android version if reporting a playback issue.</li>
        <li>For privacy or deletion requests, use a clear subject line so we can prioritize your message.</li>
    </ul>

    <h2>Operator</h2>
    <p>
        {{ config('app.name', 'Palm TV') }} is operated by {{ config('palm.company_name', 'Spy Nigerian News') }}.
        Website: <a href="{{ config('palm.website') }}" target="_blank" rel="noopener">{{ config('palm.website') }}</a>
    </p>
</article>
@endsection
