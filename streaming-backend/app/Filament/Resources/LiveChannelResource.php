<?php

namespace App\Filament\Resources;

use App\Filament\Resources\LiveChannelResource\Pages;
use App\Filament\Resources\LiveChannelResource\RelationManagers;
use App\Models\LiveChannel;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;

class LiveChannelResource extends Resource
{
    protected static ?string $model = LiveChannel::class;

    protected static ?string $navigationIcon = 'heroicon-o-rectangle-stack';

    protected static ?string $navigationGroup = 'Media Management';

    public static function form(Form $form): Form
    {
        return $form
            ->schema([
                Forms\Components\Section::make('Live Channel Details')
                    ->description('Manage live TV channel metadata, stream URLs, and availability.')
                    ->schema([
                        Forms\Components\TextInput::make('name')
                            ->label('Channel Name')
                            ->required()
                            ->maxLength(255),

                        Forms\Components\TextInput::make('slug')
                            ->label('Slug')
                            ->required()
                            ->maxLength(255)
                            ->unique(ignoreRecord: true)
                            ->helperText('URL key: lowercase letters, numbers, hyphens only (e.g. afrovibes-tv). Spaces break the mobile API route.')
                            ->regex('/^[A-Za-z0-9\-_]+$/')
                            ->validationMessages([
                                'regex' => 'Use only letters, numbers, hyphens, and underscores — no spaces.',
                            ]),

                        Forms\Components\TextInput::make('category')
                            ->label('Category')
                            ->maxLength(255),

                        Forms\Components\Select::make('source_type')
                            ->label('Source Type')
                            ->options(LiveChannel::SOURCE_TYPES)
                            ->default(LiveChannel::SOURCE_HLS)
                            ->required()
                            ->live()
                            ->helperText('YouTube channels play in the official YouTube player. Never paste a stream URL extracted from YouTube — it breaks their Terms of Service.'),

                        Forms\Components\TextInput::make('stream_url')
                            ->label('Stream URL (.m3u8)')
                            ->url()
                            ->maxLength(2048)
                            ->visible(fn (Forms\Get $get) => $get('source_type') !== LiveChannel::SOURCE_YOUTUBE)
                            ->required(fn (Forms\Get $get) => $get('source_type') !== LiveChannel::SOURCE_YOUTUBE)
                            ->rule('starts_with:https://')
                            ->helperText('Must be an HTTPS HLS URL. Prefer a master playlist with 720p + 1080p variants.'),

                        Forms\Components\TextInput::make('youtube_video_id')
                            ->label('YouTube Live Video ID')
                            ->maxLength(64)
                            ->visible(fn (Forms\Get $get) => $get('source_type') === LiveChannel::SOURCE_YOUTUBE)
                            ->required(fn (Forms\Get $get) => $get('source_type') === LiveChannel::SOURCE_YOUTUBE)
                            ->helperText('The id after watch?v= — must be the currently live broadcast, public and embeddable. This is the only field the player can play.'),

                        Forms\Components\TextInput::make('youtube_channel_id')
                            ->label('YouTube Channel ID (optional)')
                            ->maxLength(64)
                            ->visible(fn (Forms\Get $get) => $get('source_type') === LiveChannel::SOURCE_YOUTUBE)
                            ->helperText('Official channel identity. Not playable on its own — kept so the live video id can be resolved automatically later.'),

                        Forms\Components\TextInput::make('logo_path')
                            ->label('Logo URL / Path')
                            ->maxLength(2048),

                        Forms\Components\Textarea::make('description')
                            ->label('Description')
                            ->rows(4)
                            ->columnSpanFull(),

                        Forms\Components\Toggle::make('is_active')
                            ->label('Active')
                            ->default(true),

                        Forms\Components\Toggle::make('is_featured')
                            ->label('Featured')
                            ->default(false),

                        // Selling access to YouTube content behind a Palm TV
                        // subscription is not permitted; entitlement applies
                        // only to HLS we own or are licensed to distribute.
                        Forms\Components\Toggle::make('is_premium')
                            ->label('Premium Content (Requires Subscription)')
                            ->default(false)
                            ->disabled(fn (Forms\Get $get) => $get('source_type') === LiveChannel::SOURCE_YOUTUBE)
                            ->dehydrateStateUsing(fn ($state, Forms\Get $get) => $get('source_type') === LiveChannel::SOURCE_YOUTUBE
                                ? false
                                : (bool) $state)
                            ->helperText(fn (Forms\Get $get) => $get('source_type') === LiveChannel::SOURCE_YOUTUBE
                                ? 'Not available for YouTube channels — YouTube content cannot be sold behind a Palm TV subscription.'
                                : null),
                    ])
                    ->columns(2),
            ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->columns([
                Tables\Columns\ImageColumn::make('logo_path')
                    ->label('Logo')
                    ->rounded()
                    ->square(),

                Tables\Columns\TextColumn::make('name')
                    ->searchable()
                    ->sortable(),

                Tables\Columns\TextColumn::make('category')
                    ->searchable()
                    ->sortable(),

                Tables\Columns\TextColumn::make('source_type')
                    ->label('Source')
                    ->badge()
                    ->formatStateUsing(fn (?string $state) => LiveChannel::SOURCE_TYPES[$state] ?? 'HLS (.m3u8)')
                    ->color(fn (?string $state) => $state === LiveChannel::SOURCE_YOUTUBE ? 'danger' : 'success'),

                Tables\Columns\TextColumn::make('stream_url')
                    ->label('Source Reference')
                    ->state(fn (LiveChannel $record) => $record->isYoutube()
                        ? ($record->youtube_video_id ?? $record->youtube_channel_id)
                        : $record->stream_url)
                    ->limit(40),

                Tables\Columns\IconColumn::make('is_active')
                    ->label('Active')
                    ->boolean(),

                Tables\Columns\IconColumn::make('is_featured')
                    ->label('Featured')
                    ->boolean(),

                Tables\Columns\TextColumn::make('last_status')
                    ->label('Health')
                    ->badge()
                    ->color(fn (?string $state) => match ($state) {
                        'healthy' => 'success',
                        'degraded' => 'warning',
                        'offline' => 'danger',
                        default => 'gray',
                    }),

                Tables\Columns\TextColumn::make('created_at')
                    ->label('Created')
                    ->dateTime()
                    ->sortable()
                    ->toggleable(isToggledHiddenByDefault: true),
            ])
            ->filters([
                Tables\Filters\TernaryFilter::make('is_active')
                    ->label('Active'),

                Tables\Filters\SelectFilter::make('source_type')
                    ->label('Source Type')
                    ->options(LiveChannel::SOURCE_TYPES),

                Tables\Filters\SelectFilter::make('category')
                    ->label('Category')
                    ->options(fn () => LiveChannel::query()
                        ->whereNotNull('category')
                        ->distinct()
                        ->pluck('category', 'category')
                        ->toArray()),
            ])
            ->actions([
                Tables\Actions\EditAction::make(),
            ])
            ->bulkActions([
                Tables\Actions\BulkActionGroup::make([
                    Tables\Actions\DeleteBulkAction::make(),
                ]),
            ]);
    }

    public static function getRelations(): array
    {
        return [
            RelationManagers\LiveChannelStreamsRelationManager::class,
            RelationManagers\EpgProgramsRelationManager::class,
        ];
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListLiveChannels::route('/'),
            'create' => Pages\CreateLiveChannel::route('/create'),
            'edit' => Pages\EditLiveChannel::route('/{record}/edit'),
        ];
    }
}
