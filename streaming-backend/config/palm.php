<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Filament admin allowlist
    |--------------------------------------------------------------------------
    |
    | Comma-separated emails that may access /admin even if is_admin is false.
    | Must live in config (not env() in models) so config:cache works on cPanel.
    |
    */
    'admin_emails' => array_values(array_filter(array_map(
        static fn (string $email): string => strtolower(trim($email)),
        explode(',', (string) env('ADMIN_EMAILS', ''))
    ))),

];
