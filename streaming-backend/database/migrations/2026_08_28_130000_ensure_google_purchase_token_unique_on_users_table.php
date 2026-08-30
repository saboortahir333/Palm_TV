<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Production checklist columns on users:
     * - google_purchase_token (unique — one token cannot bind two accounts)
     * - subscription_expires_at (timestamp — active access gate)
     * - subscription_tier (e.g. basic, standard, premium)
     */
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            if (!Schema::hasColumn('users', 'subscription_expires_at')) {
                $table->timestamp('subscription_expires_at')->nullable();
            }
            if (!Schema::hasColumn('users', 'subscription_tier')) {
                $table->string('subscription_tier')->nullable()->after('subscription_id');
            }
        });

        // Rename legacy column from earlier IAP migration.
        if (Schema::hasColumn('users', 'play_purchase_token')
            && !Schema::hasColumn('users', 'google_purchase_token')) {
            Schema::table('users', function (Blueprint $table) {
                $table->renameColumn('play_purchase_token', 'google_purchase_token');
            });
        }

        if (!Schema::hasColumn('users', 'google_purchase_token')) {
            Schema::table('users', function (Blueprint $table) {
                $table->string('google_purchase_token', 512)
                    ->nullable()
                    ->unique()
                    ->after('subscription_expires_at');
            });
        } elseif (!$this->hasUniqueIndex('users_google_purchase_token_unique')) {
            Schema::table('users', function (Blueprint $table) {
                $table->unique('google_purchase_token');
            });
        }

        $this->dropLegacyTokenIndexes();
    }

    public function down(): void
    {
        if ($this->hasUniqueIndex('users_google_purchase_token_unique')) {
            Schema::table('users', function (Blueprint $table) {
                $table->dropUnique(['google_purchase_token']);
            });
        }

        if (Schema::hasColumn('users', 'google_purchase_token')
            && !Schema::hasColumn('users', 'play_purchase_token')) {
            Schema::table('users', function (Blueprint $table) {
                $table->renameColumn('google_purchase_token', 'play_purchase_token');
            });
        }
    }

    private function dropLegacyTokenIndexes(): void
    {
        foreach ([
            'users_play_purchase_token_index',
            'users_google_purchase_token_index',
        ] as $indexName) {
            if ($this->hasIndex($indexName)) {
                Schema::table('users', function (Blueprint $table) use ($indexName) {
                    $table->dropIndex($indexName);
                });
            }
        }
    }

    private function hasUniqueIndex(string $indexName): bool
    {
        return $this->hasIndex($indexName);
    }

    private function hasIndex(string $indexName): bool
    {
        if (!Schema::hasColumn('users', 'google_purchase_token')
            && !Schema::hasColumn('users', 'play_purchase_token')) {
            return false;
        }

        $connection = Schema::getConnection();
        $driver = $connection->getDriverName();

        if ($driver === 'sqlite') {
            $indexes = $connection->select("PRAGMA index_list('users')");

            return collect($indexes)->contains(fn ($row) => ($row->name ?? '') === $indexName);
        }

        if ($driver === 'mysql') {
            $database = $connection->getDatabaseName();
            $rows = $connection->select(
                'SELECT INDEX_NAME FROM information_schema.STATISTICS
                 WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND INDEX_NAME = ?',
                [$database, 'users', $indexName]
            );

            return $rows !== [];
        }

        return false;
    }
};
