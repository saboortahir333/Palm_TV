<?php

namespace App\Filament\Resources;

use App\Filament\Resources\AdSettingResource\Pages;
use App\Models\AdSetting;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;

class AdSettingResource extends Resource
{
    protected static ?string $model = AdSetting::class;

    protected static ?string $navigationIcon = 'heroicon-o-currency-dollar';

    protected static ?string $navigationLabel = 'AdMob Settings';

    protected static ?string $modelLabel = 'AdMob Setting';

    protected static ?string $navigationGroup = 'Monetization';

    protected static ?int $navigationSort = 20;

    public static function form(Form $form): Form
    {
        return $form
            ->schema([
                Forms\Components\Select::make('platform')
                    ->options([
                        'android' => 'Android',
                        'ios' => 'iOS',
                    ])
                    ->required()
                    ->disabled(fn (?AdSetting $record) => $record !== null),
                Forms\Components\TextInput::make('admob_app_id')
                    ->label('AdMob App ID (~)')
                    ->helperText('Format: ca-app-pub-xxxx~yyyy — must match AndroidManifest / Info.plist')
                    ->maxLength(255),
                Forms\Components\TextInput::make('app_open_id')
                    ->label('App Open unit ID')
                    ->maxLength(255),
                Forms\Components\TextInput::make('banner_id')
                    ->label('Banner unit ID')
                    ->maxLength(255),
                Forms\Components\TextInput::make('interstitial_id')
                    ->label('Interstitial unit ID')
                    ->maxLength(255),
                Forms\Components\TextInput::make('rewarded_id')
                    ->label('Rewarded unit ID')
                    ->maxLength(255),
                Forms\Components\Toggle::make('app_open_enabled')->default(true),
                Forms\Components\Toggle::make('banner_enabled')->default(true),
                Forms\Components\Toggle::make('interstitial_enabled')->default(true),
                Forms\Components\Toggle::make('rewarded_enabled')->default(true),
                Forms\Components\TextInput::make('interstitial_probability')
                    ->numeric()
                    ->minValue(0)
                    ->maxValue(100)
                    ->suffix('%')
                    ->default(100)
                    ->required(),
                Forms\Components\TextInput::make('interstitial_interval')
                    ->numeric()
                    ->minValue(0)
                    ->suffix('seconds')
                    ->default(45)
                    ->required(),
            ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->columns([
                Tables\Columns\TextColumn::make('platform')->badge()->sortable(),
                Tables\Columns\IconColumn::make('banner_enabled')->boolean()->label('Banner'),
                Tables\Columns\IconColumn::make('interstitial_enabled')->boolean()->label('Interstitial'),
                Tables\Columns\IconColumn::make('app_open_enabled')->boolean()->label('App open'),
                Tables\Columns\IconColumn::make('rewarded_enabled')->boolean()->label('Rewarded'),
                Tables\Columns\TextColumn::make('interstitial_interval')->label('Interval (s)'),
                Tables\Columns\TextColumn::make('updated_at')->dateTime()->sortable(),
            ])
            ->actions([
                Tables\Actions\EditAction::make(),
            ])
            ->bulkActions([]);
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListAdSettings::route('/'),
            'create' => Pages\CreateAdSetting::route('/create'),
            'edit' => Pages\EditAdSetting::route('/{record}/edit'),
        ];
    }
}
