<?php

namespace App\Jobs;

use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;
use Kreait\Firebase\Contract\Messaging;
use Kreait\Firebase\Messaging\CloudMessage;
use Kreait\Firebase\Messaging\Notification;

class SendNewContentNotification implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;

    public $title;
    public $body;
    public $imageUrl;

    /**
     * Create a new job instance.
     */
    public function __construct($title, $body, $imageUrl = null)
    {
        $this->title = $title;
        $this->body = $body;
        $this->imageUrl = $imageUrl;
    }

    /**
     * Execute the job.
     * Uses the kreait/firebase-php v7+ compatible API (toTopic instead of withTarget).
     */
    public function handle(Messaging $messaging): void
    {
        try {
            $notification = Notification::create($this->title, $this->body);
            if ($this->imageUrl) {
                $notification = $notification->withImageUrl($this->imageUrl);
            }

            // v7+ API: CloudMessage::new()->toTopic() replaces ::withTarget('topic', ...)
            $message = CloudMessage::new()
                ->toTopic('new_content')
                ->withNotification($notification);

            $messaging->send($message);
        } catch (\Throwable $e) {
            // Silently fail — a notification failure should never block content creation.
            \Illuminate\Support\Facades\Log::warning(
                'SendNewContentNotification failed: ' . $e->getMessage()
            );
        }
    }
}
