<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\Mail;

class MailTestCommand extends Command
{
    protected $signature = 'mail:test {email : Destination email address}';

    protected $description = 'Send a plain test email using the current MAIL_* config';

    public function handle(): int
    {
        $email = (string) $this->argument('email');

        $this->info('Mailer: ' . config('mail.default'));
        $this->info('From: ' . config('mail.from.address'));
        $this->info('Host: ' . (config('mail.mailers.smtp.host') ?? 'n/a'));
        $this->info('Port: ' . (config('mail.mailers.smtp.port') ?? 'n/a'));
        $this->info('Sending to: ' . $email);

        try {
            Mail::raw(
                'Palm TV mail test at ' . now()->toDateTimeString() . '. If you received this, SMTP/sendmail is working.',
                function ($message) use ($email) {
                    $message->to($email)->subject('Palm TV mail test');
                }
            );

            $this->info('SUCCESS: Laravel accepted the message with no exception.');
            $this->warn('If inbox is empty, check spam and cPanel → Email → Track Delivery.');

            return self::SUCCESS;
        } catch (\Throwable $e) {
            $this->error('FAILED: ' . $e->getMessage());

            return self::FAILURE;
        }
    }
}
