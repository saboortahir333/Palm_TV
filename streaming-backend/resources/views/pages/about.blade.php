@extends('layouts.public')

@section('title', 'About Us — ' . config('app.name', 'Palm TV'))
@section('meta_description', 'Learn about Palm TV — movies, series, clips, and Live TV streaming for Android.')

@section('content')
<section class="hero">
    <div class="eyebrow">About Palm TV</div>
    <h1>Your streaming home for movies, series, clips &amp; Live TV</h1>
    <p class="lead">
        {{ config('app.name', 'Palm TV') }} brings on-demand entertainment and live channels together in one
        polished Android experience — built for viewers who want discovery, playback, and offline access in a single app.
    </p>
    <div class="meta-row">
        <span class="meta-pill">Movies &amp; series</span>
        <span class="meta-pill">Live TV</span>
        <span class="meta-pill">Offline downloads</span>
        <span class="meta-pill">Account sync</span>
    </div>
</section>

<article class="content-card">
    <h2>Our mission</h2>
    <p>
        We built {{ config('app.name', 'Palm TV') }} to make premium-feeling streaming accessible: browse curated rows,
        resume where you left off, save favorites, and watch on your schedule — at home or on the go.
    </p>

    <div class="feature-grid">
        <div class="feature-card">
            <h3>Discover</h3>
            <p>Home feed, search, categories, and Live TV rows help you find what to watch next.</p>
        </div>
        <div class="feature-card">
            <h3>Watch</h3>
            <p>Adaptive streaming, quality preferences, and a focused player designed for long sessions.</p>
        </div>
        <div class="feature-card">
            <h3>Return</h3>
            <p>Watch history, continue watching, and synced favorites follow your account across devices.</p>
        </div>
        <div class="feature-card">
            <h3>Download</h3>
            <p>Save titles for offline viewing when you need playback without a connection.</p>
        </div>
    </div>

    <h2>Who we are</h2>
    <p>
        {{ config('app.name', 'Palm TV') }} is operated by {{ config('palm.company_name', 'Spy Nigerian News') }}.
        Our team maintains the mobile app, streaming API, and content catalog that power the experience you see in the app.
    </p>

    <h2>What we believe</h2>
    <ul>
        <li>Streaming should feel fast, clear, and trustworthy — not cluttered.</li>
        <li>Your account data should stay under your control, with transparent policies.</li>
        <li>Quality playback and reliability matter as much as catalog size.</li>
    </ul>

    <h2>Get in touch</h2>
    <p>
        Questions, partnerships, or support?
        Visit our <a href="{{ route('contact') }}">Contact page</a> or email
        <a href="mailto:{{ config('palm.support_email') }}">{{ config('palm.support_email') }}</a>.
    </p>
</article>
@endsection
