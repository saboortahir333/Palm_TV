<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use App\Models\LiveChannel;
use Kreait\Firebase\Contract\Messaging;
use Kreait\Firebase\Messaging\CloudMessage;
use Kreait\Firebase\Messaging\Notification;

class NotifyLiveEventStarting extends Command
{
    /**
     * The name and signature of the console command.
     *
     * @var string
     */
    protected $signature = 'app:notify-live-event';

    /**
     * The console command description.
     *
     * @var string
     */
    protected $description = 'Send push notifications for live events starting soon';

    /**
     * Execute the console command.
     */
    public function handle(Messaging $messaging)
    {
        // Get events starting in the next 15 minutes
        $events = LiveChannel::where('is_active', true)
            ->whereNotNull('starts_at')
            ->whereBetween('starts_at', [now(), now()->addMinutes(15)])
            ->get();

        $count = 0;

        foreach ($events as $event) {
            try {
                $notification = Notification::create(
                    'Live Event Starting Soon!',
                    "{$event->name} is starting soon. Tune in now!"
                );
                
                if ($event->logo_path) {
                    // In a real app you might want to ensure this is an absolute URL
                    // $notification = $notification->withImageUrl(asset('storage/' . $event->logo_path));
                }

                $message = CloudMessage::withTarget('topic', 'live_events')
                    ->withNotification($notification)
                    ->withData([
                        'type' => 'live',
                        'channel_id' => (string) $event->id,
                        'slug' => (string) $event->slug,
                        'title' => (string) $event->name,
                    ]);

                $messaging->send($message);
                $count++;
            } catch (\Exception $e) {
                $this->error('Failed to send notification for event ' . $event->id . ': ' . $e->getMessage());
            }
        }

        $this->info("Sent live event notifications for {$count} events.");
    }
}
