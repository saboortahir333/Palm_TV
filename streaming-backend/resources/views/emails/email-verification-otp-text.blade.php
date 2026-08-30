Hi {{ $userName }},

Thanks for signing up for {{ config('app.name') }}. Use this verification code:

{{ $otp }}

This code expires in {{ $expiresInMinutes }} minutes.

If you did not create an account, you can ignore this email.

{{ config('app.name') }}
