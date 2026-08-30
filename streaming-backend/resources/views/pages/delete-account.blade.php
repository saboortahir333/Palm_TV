@extends('layouts.public')

@section('title', 'Delete Account — ' . config('app.name', 'Palm TV'))
@section('meta_description', 'How to request deletion of your Palm TV account and associated data.')

@section('content')
<section class="hero">
    <div class="eyebrow">Account</div>
    <h1>Delete your account</h1>
    <p class="lead">
        Request permanent deletion of your {{ config('app.name', 'Palm TV') }} account and associated personal data.
    </p>
</section>

<article class="content-card">
    <h2>How to request account deletion</h2>
    <ol>
        <li>Email <a href="mailto:{{ config('palm.support_email') }}?subject={{ rawurlencode(config('app.name', 'Palm TV') . ' Account Deletion Request') }}">{{ config('palm.support_email') }}</a></li>
        <li>Use the subject line: <strong>{{ config('app.name', 'Palm TV') }} Account Deletion Request</strong></li>
        <li>Include the email address registered with your account</li>
        <li>Confirm that you want your account and associated data permanently deleted</li>
    </ol>
    <p>
        We verify account ownership and usually complete deletion within <strong>30 days</strong> of verification.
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
        <li>Records required for legal, security, fraud-prevention, or accounting obligations</li>
        <li>Anonymized or aggregated analytics that no longer identify you</li>
        <li>Offline downloads on your device — remove these in the App or device storage</li>
    </ul>

    <h2>Partial deletion</h2>
    <p>
        If you need specific data removed without closing your account, email
        <a href="mailto:{{ config('palm.support_email') }}">{{ config('palm.support_email') }}</a>
        and describe what you want removed. We review requests case by case.
    </p>

    <h2>Related policies</h2>
    <p>
        <a href="{{ route('privacy') }}">Privacy Policy</a> ·
        <a href="{{ route('contact') }}">Contact Us</a>
    </p>
</article>
@endsection
