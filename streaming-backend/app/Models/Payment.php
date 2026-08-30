<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Payment extends Model
{
    use HasFactory;

    protected $fillable = [
        'user_id',
        'gateway',
        'amount',
        'status',
        'transaction_id',
        'purchase_token',
        'play_product_id',
        'play_order_id',
        'platform',
    ];

    public function user()
    {
        return $this->belongsTo(User::class);
    }
}
