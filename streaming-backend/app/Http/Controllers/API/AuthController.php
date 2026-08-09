<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Mail\EmailVerificationOtpMail;
use App\Mail\PasswordResetOtpMail;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Validation\Rules\Password;

class AuthController extends Controller
{
    private const OTP_LENGTH = 6;
    private const OTP_EXPIRE_MINUTES = 15;
    private const OTP_MAX_ATTEMPTS = 5;

    public function register(Request $request)
    {
        $request->validate([
            'name' => 'required|string|max:255',
            'email' => 'required|string|email|max:255|unique:users',
            'password' => ['required', 'confirmed', Password::min(8)],
        ]);

        $email = strtolower(trim($request->email));

        $user = User::create([
            'name' => $request->name,
            'email' => $email,
            'password' => $request->password,
            'email_verified_at' => null,
        ]);

        $mailResult = $this->issueEmailVerificationOtp($user);

        $payload = [
            'success' => true,
            'message' => $mailResult['sent']
                ? 'Account created. Please verify the code sent to your email.'
                : 'Account created, but we could not send the verification email. Tap Resend on the next screen.',
            'data' => [
                'requires_email_verification' => true,
                'email' => $user->email,
                'user' => [
                    'id' => $user->id,
                    'name' => $user->name,
                    'email' => $user->email,
                ],
            ],
        ];

        if (isset($mailResult['debug_otp'])) {
            $payload['debug_otp'] = $mailResult['debug_otp'];
        }

        if (isset($mailResult['mail_error'])) {
            $payload['mail_error'] = $mailResult['mail_error'];
        }

        return response()->json($payload, 201);
    }

    /**
     * Verify signup OTP and mark the account email as verified.
     */
    public function verifyEmailOtp(Request $request)
    {
        $request->validate([
            'email' => 'required|string|email|max:255',
            'otp' => 'required|string|size:' . self::OTP_LENGTH,
        ]);

        $email = strtolower(trim($request->email));
        $otp = trim($request->otp);
        $attemptKey = 'verify-email-otp:' . $email;

        if (RateLimiter::tooManyAttempts($attemptKey, self::OTP_MAX_ATTEMPTS)) {
            $seconds = RateLimiter::availableIn($attemptKey);

            return response()->json([
                'success' => false,
                'message' => "Too many invalid attempts. Try again in {$seconds} seconds.",
            ], 429);
        }

        $user = User::where('email', $email)->first();

        if (!$user) {
            RateLimiter::hit($attemptKey, 900);

            return response()->json([
                'success' => false,
                'message' => 'Invalid or expired verification code.',
            ], 422);
        }

        if ($user->email_verified_at) {
            DB::table('email_verification_tokens')->where('email', $email)->delete();
            RateLimiter::clear($attemptKey);

            return response()->json([
                'success' => true,
                'message' => 'Email already verified. You can sign in.',
            ], 200);
        }

        $record = DB::table('email_verification_tokens')->where('email', $email)->first();

        if (!$record || !$this->isOtpValid($record, $otp)) {
            RateLimiter::hit($attemptKey, 900);

            return response()->json([
                'success' => false,
                'message' => 'Invalid or expired verification code.',
            ], 422);
        }

        $user->forceFill([
            'email_verified_at' => now(),
        ])->save();

        DB::table('email_verification_tokens')->where('email', $email)->delete();
        RateLimiter::clear($attemptKey);
        RateLimiter::clear('resend-email-otp:' . $email);

        return response()->json([
            'success' => true,
            'message' => 'Account verified successfully. Please sign in.',
        ], 200);
    }

    /**
     * Resend signup email verification OTP.
     */
    public function resendEmailOtp(Request $request)
    {
        $request->validate([
            'email' => 'required|string|email|max:255',
        ]);

        $email = strtolower(trim($request->email));
        $throttleKey = 'resend-email-otp:' . $email;

        if (RateLimiter::tooManyAttempts($throttleKey, 1)) {
            $seconds = RateLimiter::availableIn($throttleKey);

            return response()->json([
                'success' => false,
                'message' => "Please wait {$seconds} seconds before requesting another code.",
            ], 429);
        }

        RateLimiter::hit($throttleKey, 60);

        $user = User::where('email', $email)->first();

        // Generic response — avoid email enumeration
        $genericMessage = 'If an unverified account exists for this email, a new code has been sent.';

        if (!$user) {
            return response()->json([
                'success' => true,
                'message' => $genericMessage,
            ], 200);
        }

        if ($user->email_verified_at) {
            return response()->json([
                'success' => true,
                'message' => 'This email is already verified. You can sign in.',
                'data' => [
                    'already_verified' => true,
                ],
            ], 200);
        }

        $mailResult = $this->issueEmailVerificationOtp($user);

        if (!$mailResult['sent']) {
            $payload = [
                'success' => false,
                'message' => 'Unable to send verification email right now. Please try again later.',
            ];

            if (isset($mailResult['mail_error'])) {
                $payload['mail_error'] = $mailResult['mail_error'];
            }

            return response()->json($payload, 500);
        }

        $payload = [
            'success' => true,
            'message' => $genericMessage,
        ];

        if (isset($mailResult['debug_otp'])) {
            $payload['debug_otp'] = $mailResult['debug_otp'];
        }

        return response()->json($payload, 200);
    }

    public function login(Request $request)
    {
        $request->validate([
            'email' => 'required|string|email',
            'password' => 'required|string',
        ]);

        $user = User::where('email', $request->email)->first();

        if (!$user || !Hash::check($request->password, $user->password)) {
            return response()->json([
                'success' => false,
                'message' => 'Invalid login credentials',
            ], 401);
        }

        if (!$user->email_verified_at) {
            return response()->json([
                'success' => false,
                'message' => 'Please verify your email before signing in.',
                'error_code' => 'email_not_verified',
                'data' => [
                    'email' => $user->email,
                    'requires_email_verification' => true,
                ],
            ], 403);
        }

        // Cap token pile-up: revoke previous mobile tokens, keep session clean.
        $user->tokens()->where('name', 'mobile-app')->delete();
        $token = $user->createToken('mobile-app')->plainTextToken;

        return response()->json([
            'success' => true,
            'data' => [
                'user' => $user->makeHidden(['fcm_token']),
                'token' => $token
            ]
        ], 200);
    }

    public function logout(Request $request)
    {
        $request->user()->currentAccessToken()->delete();

        return response()->json([
            'success' => true,
            'message' => 'Logged out successfully'
        ], 200);
    }

    public function updateFcmToken(Request $request)
    {
        $request->validate([
            'fcm_token' => 'required|string'
        ]);

        $request->user()->update([
            'fcm_token' => $request->fcm_token
        ]);

        return response()->json([
            'success' => true,
            'message' => 'FCM token updated successfully'
        ], 200);
    }

    /**
     * Send a 6-digit OTP to the user's email for password reset.
     * Always returns a generic success message to avoid email enumeration.
     */
    public function forgotPassword(Request $request)
    {
        $request->validate([
            'email' => 'required|string|email|max:255',
        ]);

        $email = strtolower(trim($request->email));
        $throttleKey = 'forgot-password:' . $email;

        if (RateLimiter::tooManyAttempts($throttleKey, 1)) {
            $seconds = RateLimiter::availableIn($throttleKey);

            return response()->json([
                'success' => false,
                'message' => "Please wait {$seconds} seconds before requesting another code.",
            ], 429);
        }

        RateLimiter::hit($throttleKey, 60);

        $user = User::where('email', $email)->first();

        // Generic response — do not reveal whether the email exists
        $genericMessage = 'If an account exists for this email, a password reset code has been sent.';

        if (!$user) {
            return response()->json([
                'success' => true,
                'message' => $genericMessage,
            ], 200);
        }

        $otp = $this->generateOtp();

        DB::table('password_reset_tokens')->updateOrInsert(
            ['email' => $email],
            [
                'token' => Hash::make($otp),
                'created_at' => now(),
            ]
        );

        // Clear previous verify-attempt counters when a new OTP is issued
        RateLimiter::clear('verify-reset-otp:' . $email);

        try {
            Mail::to($user->email)->send(
                new PasswordResetOtpMail(
                    otp: $otp,
                    userName: $user->name ?: 'there',
                    expiresInMinutes: self::OTP_EXPIRE_MINUTES,
                )
            );
        } catch (\Throwable $e) {
            report($e);
            \Log::error('Password reset email failed', [
                'email' => $email,
                'error' => $e->getMessage(),
            ]);

            $payload = [
                'success' => false,
                'message' => 'Unable to send reset email right now. Please try again later.',
            ];

            // Never expose SMTP details outside local development
            if (app()->environment('local') && filter_var(env('MAIL_DEBUG', false), FILTER_VALIDATE_BOOLEAN)) {
                $payload['mail_error'] = $e->getMessage();
            }

            return response()->json($payload, 500);
        }

        $payload = [
            'success' => true,
            'message' => $genericMessage,
        ];

        // Local only — never leak OTP on production even if APP_DEBUG is mis-set
        if (app()->environment('local') && config('app.debug')) {
            $payload['debug_otp'] = $otp;
        }

        return response()->json($payload, 200);
    }

    /**
     * Verify the OTP before allowing the user to set a new password.
     */
    public function verifyResetOtp(Request $request)
    {
        $request->validate([
            'email' => 'required|string|email|max:255',
            'otp' => 'required|string|size:' . self::OTP_LENGTH,
        ]);

        $email = strtolower(trim($request->email));
        $otp = trim($request->otp);

        $attemptKey = 'verify-reset-otp:' . $email;

        if (RateLimiter::tooManyAttempts($attemptKey, self::OTP_MAX_ATTEMPTS)) {
            $seconds = RateLimiter::availableIn($attemptKey);

            return response()->json([
                'success' => false,
                'message' => "Too many invalid attempts. Try again in {$seconds} seconds.",
            ], 429);
        }

        $record = DB::table('password_reset_tokens')->where('email', $email)->first();

        if (!$record || !$this->isOtpValid($record, $otp)) {
            RateLimiter::hit($attemptKey, 900);

            return response()->json([
                'success' => false,
                'message' => 'Invalid or expired verification code.',
            ], 422);
        }

        RateLimiter::clear($attemptKey);

        return response()->json([
            'success' => true,
            'message' => 'Verification code confirmed. You can now set a new password.',
        ], 200);
    }

    /**
     * Reset password using email + OTP + new password.
     */
    public function resetPassword(Request $request)
    {
        $request->validate([
            'email' => 'required|string|email|max:255',
            'otp' => 'required|string|size:' . self::OTP_LENGTH,
            'password' => ['required', 'confirmed', Password::min(8)],
        ]);

        $email = strtolower(trim($request->email));
        $otp = trim($request->otp);

        $attemptKey = 'verify-reset-otp:' . $email;

        if (RateLimiter::tooManyAttempts($attemptKey, self::OTP_MAX_ATTEMPTS)) {
            $seconds = RateLimiter::availableIn($attemptKey);

            return response()->json([
                'success' => false,
                'message' => "Too many invalid attempts. Try again in {$seconds} seconds.",
            ], 429);
        }

        $record = DB::table('password_reset_tokens')->where('email', $email)->first();

        if (!$record || !$this->isOtpValid($record, $otp)) {
            RateLimiter::hit($attemptKey, 900);

            return response()->json([
                'success' => false,
                'message' => 'Invalid or expired verification code.',
            ], 422);
        }

        $user = User::where('email', $email)->first();

        if (!$user) {
            return response()->json([
                'success' => false,
                'message' => 'Unable to reset password for this account.',
            ], 404);
        }

        $user->forceFill([
            'password' => $request->password,
        ])->save();

        // Invalidate all existing API sessions after password change
        $user->tokens()->delete();

        DB::table('password_reset_tokens')->where('email', $email)->delete();
        RateLimiter::clear($attemptKey);
        RateLimiter::clear('forgot-password:' . $email);

        return response()->json([
            'success' => true,
            'message' => 'Password reset successfully. Please sign in with your new password.',
        ], 200);
    }

    /**
     * Store a hashed signup OTP and email it to the user.
     *
     * @return array{sent: bool, debug_otp?: string, mail_error?: string}
     */
    private function issueEmailVerificationOtp(User $user): array
    {
        $email = strtolower(trim($user->email));
        $otp = $this->generateOtp();

        DB::table('email_verification_tokens')->updateOrInsert(
            ['email' => $email],
            [
                'token' => Hash::make($otp),
                'created_at' => now(),
            ]
        );

        RateLimiter::clear('verify-email-otp:' . $email);

        try {
            Mail::to($user->email)->send(
                new EmailVerificationOtpMail(
                    otp: $otp,
                    userName: $user->name ?: 'there',
                    expiresInMinutes: self::OTP_EXPIRE_MINUTES,
                )
            );
        } catch (\Throwable $e) {
            report($e);
            \Log::error('Email verification OTP failed', [
                'email' => $email,
                'error' => $e->getMessage(),
                'mailer' => config('mail.default'),
                'from' => config('mail.from.address'),
            ]);

            $result = ['sent' => false];

            // Opt-in via MAIL_DEBUG=true (safe only while diagnosing mail on the server).
            if (filter_var(env('MAIL_DEBUG', false), FILTER_VALIDATE_BOOLEAN)) {
                $result['mail_error'] = $e->getMessage();
            }

            return $result;
        }

        \Log::info('Email verification OTP sent', [
            'email' => $email,
            'mailer' => config('mail.default'),
        ]);

        $result = ['sent' => true];

        // Never expose OTP outside local/debug — keep production safe.
        if (app()->environment('local') && config('app.debug')) {
            $result['debug_otp'] = $otp;
        }

        return $result;
    }

    private function generateOtp(): string
    {
        return str_pad((string) random_int(0, 999999), self::OTP_LENGTH, '0', STR_PAD_LEFT);
    }

    private function isOtpValid(object $record, string $otp): bool
    {
        if (empty($record->created_at)) {
            return false;
        }

        $createdAt = \Carbon\Carbon::parse($record->created_at);

        if ($createdAt->copy()->addMinutes(self::OTP_EXPIRE_MINUTES)->isPast()) {
            return false;
        }

        return Hash::check($otp, $record->token);
    }
}
