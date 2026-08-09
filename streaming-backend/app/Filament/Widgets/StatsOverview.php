<?php

namespace App\Filament\Widgets;

use App\Models\User;
use App\Models\Video;
use Filament\Widgets\StatsOverviewWidget as BaseWidget;
use Filament\Widgets\StatsOverviewWidget\Stat;

class StatsOverview extends BaseWidget
{
    protected function getStats(): array
    {
        return [
            Stat::make('Total Users', User::count())
                ->description('Registered accounts')
                ->descriptionIcon('heroicon-m-users')
                ->color('success'),
            Stat::make('Media Content', Video::count())
                ->description('Movies & Series uploaded')
                ->descriptionIcon('heroicon-m-film')
                ->color('primary'),
        ];
    }
}
