<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Verify Your Email</title>
</head>
<body style="margin:0;padding:0;background:#0f172a;font-family:Arial,Helvetica,sans-serif;color:#e2e8f0;">
    <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background:#0f172a;padding:32px 16px;">
        <tr>
            <td align="center">
                <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:520px;background:#1e293b;border-radius:16px;padding:32px;">
                    <tr>
                        <td>
                            <h1 style="margin:0 0 16px;font-size:22px;color:#ffffff;">Verify Your Email</h1>
                            <p style="margin:0 0 16px;font-size:15px;line-height:1.5;color:#cbd5e1;">
                                Hi {{ $userName }},
                            </p>
                            <p style="margin:0 0 20px;font-size:15px;line-height:1.5;color:#cbd5e1;">
                                Thanks for signing up for {{ config('app.name') }}. Use this verification code:
                            </p>
                            <p style="margin:0 0 20px;text-align:center;font-size:32px;font-weight:700;letter-spacing:6px;color:#22c55e;">
                                {{ $otp }}
                            </p>
                            <p style="margin:0 0 16px;font-size:14px;line-height:1.5;color:#94a3b8;">
                                This code expires in <strong style="color:#e2e8f0;">{{ $expiresInMinutes }} minutes</strong>.
                            </p>
                            <p style="margin:0;font-size:13px;line-height:1.5;color:#64748b;">
                                If you did not create an account, you can ignore this email.
                            </p>
                        </td>
                    </tr>
                </table>
            </td>
        </tr>
    </table>
</body>
</html>
