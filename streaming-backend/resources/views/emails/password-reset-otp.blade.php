<x-mail::message>
# Password Reset Code

Hi {{ $userName }},

You requested to reset your password. Use the verification code below:

<x-mail::panel>
**{{ $otp }}**
</x-mail::panel>

This code expires in **{{ $expiresInMinutes }} minutes**.

If you did not request a password reset, you can safely ignore this email. Your password will remain unchanged.

Thanks,<br>
{{ config('app.name') }}
</x-mail::message>
