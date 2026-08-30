<?php

namespace App\Filament\Resources\VideoResource\RelationManagers;

use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\RelationManagers\RelationManager;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\SoftDeletingScope;

class EpisodesRelationManager extends RelationManager
{
    protected static string $relationship = 'episodes';

    public function form(Form $form): Form
    {
        return $form
            ->schema([
                Forms\Components\TextInput::make('season_number')
                    ->required()
                    ->numeric()
                    ->default(1),
                Forms\Components\TextInput::make('episode_number')
                    ->required()
                    ->numeric(),
                Forms\Components\TextInput::make('title')
                    ->required()
                    ->maxLength(255),
                Forms\Components\Select::make('video_source_type')
                    ->label('Video Source')
                    ->options([
                        'url' => 'Direct Video URL',
                        'upload' => 'Upload Video File',
                    ])
                    ->default('url')
                    ->dehydrated(false)
                    ->live(),
                Forms\Components\TextInput::make('video_url')
                    ->label('Direct Video URL')
                    ->url()
                    ->maxLength(2048)
                    ->helperText('HTTPS HLS/MP4 you host, or official YouTube watch URL (e.g. Doordarshan) for in-app embed.')
                    ->required(fn (Forms\Get $get) => $get('video_source_type') === 'url')
                    ->visible(fn (Forms\Get $get) => $get('video_source_type') === 'url'),
                Forms\Components\FileUpload::make('video_path')
                    ->label('Upload Video File')
                    ->acceptedFileTypes(['video/mp4', 'video/x-matroska', 'video/webm'])
                    ->directory('episode-videos')
                    ->required(fn (Forms\Get $get) => $get('video_source_type') === 'upload')
                    ->visible(fn (Forms\Get $get) => $get('video_source_type') === 'upload'),
                Forms\Components\Textarea::make('description')
                    ->columnSpanFull(),
                Forms\Components\FileUpload::make('thumbnail_path')
                    ->image()
                    ->directory('thumbnails')
                    ->columnSpanFull(),
            ]);
    }

    public function table(Table $table): Table
    {
        return $table
            ->recordTitleAttribute('title')
            ->columns([
                Tables\Columns\TextColumn::make('season_number')->sortable(),
                Tables\Columns\TextColumn::make('episode_number')->sortable(),
                Tables\Columns\TextColumn::make('title')->searchable(),
                Tables\Columns\ImageColumn::make('thumbnail_path'),
            ])
            ->filters([
                //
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
