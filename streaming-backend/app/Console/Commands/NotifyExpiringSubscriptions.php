<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use App\Models\User;
use Kreait\Firebase\Contract\Messaging;
use Kreait\Firebase\Messaging\CloudMessage;
use Kreait\Firebase\Messaging\Notification;

class NotifyExpiringSubscriptions extends Command
{
    /**
     * The name and signature of the console command.
     *
     * @var string
     */
    protected $signature = 'app:notify-expiring-subscriptions';

    /**
     * The console command description.
     *
     * @var string
     */
    protected $description = 'Send push notifications to users whose subscription expires in 3 days';

    /**
     * Execute the console command.
     */
    public function handle(Messaging $messaging)
    {
        // Get users whose subscription expires exactly 3 days from now (within the current day)
        $users = User::whereNotNull('fcm_token')
            ->whereNotNull('subscription_expires_at')
            ->whereDate('subscription_expires_at', '=', now()->addDays(3)->toDateString())
            ->get();

        $count = 0;

        foreach ($users as $user) {
            try {
                $notification = Notification::create(
                    'Subscription Expiring Soon',
                    'Hi ' . $user->name . ', your premium subscription will expire in 3 days. Renew now to avoid interruption.'
                );

                $message = CloudMessage::withTarget('token', $user->fcm_token)
                    ->withNotification($notification);

                $messaging->send($message);
                $count++;
            } catch (\Exception $e) {
                $this->error('Failed to send to user ' . $user->id . ': ' . $e->getMessage());
            }
        }

        $this->info("Sent expiration notifications to {$count} users.");
    }
}
