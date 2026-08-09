<?php

namespace App\Filament\Resources\LiveChannelResource\RelationManagers;

use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\RelationManagers\RelationManager;
use Filament\Tables;
use Filament\Tables\Table;

/**
 * HLS backup mirrors for a live channel (Phase 3 failover).
 * Cloned from VOD StreamsRelationManager — not used for YouTube rows.
 */
class LiveChannelStreamsRelationManager extends RelationManager
{
    protected static string $relationship = 'allMirrors';

    protected static ?string $title = 'HLS Mirrors (failover)';

    public static function canViewForRecord($ownerRecord, string $pageClass): bool
    {
        return $ownerRecord->source_type !== \App\Models\LiveChannel::SOURCE_YOUTUBE;
    }

    public function form(Form $form): Form
    {
        return $form
            ->schema([
                Forms\Components\TextInput::make('url')
                    ->label('Mirror Stream URL (.m3u8)')
                    ->url()
                    ->required()
                    ->maxLength(2048)
                    ->rule('starts_with:https://'),

                Forms\Components\TextInput::make('label')
                    ->label('Label')
                    ->placeholder('Backup 1')
                    ->maxLength(64),

                Forms\Components\TextInput::make('priority')
                    ->label('Priority (1 = tried first after primary)')
                    ->numeric()
                    ->default(1)
                    ->required(),

                Forms\Components\Toggle::make('is_active')
                    ->label('Active')
                    ->default(true),
            ]);
    }

    public function table(Table $table): Table
    {
        return $table
            ->recordTitleAttribute('url')
            ->columns([
                Tables\Columns\TextColumn::make('label')->placeholder('—'),
                Tables\Columns\TextColumn::make('url')->limit(50)->searchable(),
                Tables\Columns\TextColumn::make('priority')->sortable(),
                Tables\Columns\IconColumn::make('is_active')->boolean(),
            ])
            ->headerActions([
                Tables\Actions\CreateAction::make(),
            ])
            ->actions([
                Tables\Actions\EditAction::make(),
                Tables\Actions\DeleteAction::make(),
            ])
            ->bulkActions([
                Tables\Actions\BulkActionGroup::make([
                    Tables\Actions\DeleteBulkAction::make(),
                ]),
            ]);
    }
}
