<?php

namespace App\Filament\Resources;

use App\Filament\Resources\VideoResource\Pages;
use App\Filament\Resources\VideoResource\RelationManagers;
use App\Models\Video;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\Resource;
use Filament\Tables;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\SoftDeletingScope;

class VideoResource extends Resource
{
    protected static ?string $model = Video::class;

    protected static ?string $navigationIcon = 'heroicon-o-video-camera';
    
    protected static ?string $navigationGroup = 'Media Management';

    public static function form(Form $form): Form
    {
        return $form
            ->schema([
                Forms\Components\Section::make('Video Details')
                    ->description('Manage your video file configurations, stream sources, and metadata.')
                    ->schema([
                        Forms\Components\TextInput::make('title')
                            ->required()
                            ->maxLength(255),
                        
                        Forms\Components\Select::make('video_type')
                            ->options([
                                'vod' => 'Video-on-Demand (Movie)',
                                'series' => 'Series / Show',
                                'clip' => 'Short Clip',
                                'live' => 'Live Stream URL',
                            ])
                            ->required()
                            ->default('vod')
                            ->helperText('For Series / Show, add licensed episode stream URLs under the Episodes tab.'),

                        Forms\Components\TextInput::make('video_url')
                            ->label('Video Source Link / Path')
                            ->maxLength(2048)
                            ->helperText('Movies/clips: https HLS/MP4 or storage path. Series: leave blank or set first episode. Episodes may use official YouTube watch URLs for in-app embed.'),

                        Forms\Components\Select::make('category_id')
                            ->relationship('category', 'name')
                            ->searchable()
                            ->preload(),

                        Forms\Components\Select::make('content_region')
                            ->label('Content region')
                            ->options([
                                'IN' => 'India (IN)',
                                'NG' => 'Nigeria (NG)',
                                'US' => 'United States (US)',
                                'GB' => 'United Kingdom (GB)',
                            ])
                            ->searchable()
                            ->nullable(),

                        Forms\Components\Select::make('content_language')
                            ->label('Content language')
                            ->options([
                                'hi' => 'Hindi (hi)',
                                'en' => 'English (en)',
                                'ta' => 'Tamil (ta)',
                                'te' => 'Telugu (te)',
                                'ml' => 'Malayalam (ml)',
                                'kn' => 'Kannada (kn)',
                                'bn' => 'Bengali (bn)',
                                'mr' => 'Marathi (mr)',
                            ])
                            ->searchable()
                            ->nullable(),

                        Forms\Components\TextInput::make('duration')
                            ->label('Duration (In Seconds)')
                            ->numeric()
                            ->placeholder('Leave blank for live streams'),

                        Forms\Components\Textarea::make('description')
                            ->rows(4)
                            ->columnSpanFull(),

                        Forms\Components\FileUpload::make('thumbnail_path')
                            ->label('Video Poster Artwork')
                            ->image()
                            ->directory('thumbnails')
                            ->columnSpanFull(),

                        Forms\Components\Toggle::make('is_featured')
                            ->default(false),

                        Forms\Components\Toggle::make('is_premium')
                            ->label('Premium Content (Requires Subscription)')
                            ->default(false),

                        Forms\Components\Toggle::make('is_active')
                            ->default(true),
                    ])->columns(2)
            ]);
    }

    public static function table(Table $table): Table
    {
        return $table
            ->columns([
                Tables\Columns\ImageColumn::make('thumbnail_path')
                    ->label('Poster'),
                
                Tables\Columns\TextColumn::make('title')
                    ->searchable()
                    ->sortable(),
                
                Tables\Columns\TextColumn::make('video_type')
                    ->badge()
                    ->color(fn (string $state): string => match ($state) {
                        'vod' => 'info',
                        'series' => 'warning',
                        'clip' => 'primary',
                        'live' => 'success',
                        default => 'gray',
                    }),

                Tables\Columns\TextColumn::make('content_region')
                    ->label('Region')
                    ->badge()
                    ->toggleable(),

                Tables\Columns\TextColumn::make('content_language')
                    ->label('Lang')
                    ->toggleable(),
                
                Tables\Columns\TextColumn::make('category.name')
                    ->searchable(),
                
                Tables\Columns\IconColumn::make('is_featured')
                    ->boolean(),
                
                Tables\Columns\IconColumn::make('is_active')
                    ->boolean(),
                
                Tables\Columns\TextColumn::make('created_at')
                    ->dateTime()
                    ->sortable()
                    ->toggleable(isToggledHiddenByDefault: true),
            ])
            ->filters([
                Tables\Filters\SelectFilter::make('video_type')
                    ->options([
                        'vod' => 'Movie',
                        'series' => 'Series / Show',
                        'clip' => 'Clip',
                        'live' => 'Live',
                    ]),
                Tables\Filters\SelectFilter::make('content_region')
                    ->label('Region')
                    ->options([
                        'IN' => 'India',
                        'NG' => 'Nigeria',
                        'US' => 'United States',
                        'GB' => 'United Kingdom',
                    ]),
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
            RelationManagers\StreamsRelationManager::class,
            RelationManagers\EpisodesRelationManager::class,
        ];
    }

    public static function getPages(): array
    {
        return [
            'index' => Pages\ListVideos::route('/'),
            'create' => Pages\CreateVideo::route('/create'),
            'edit' => Pages\EditVideo::route('/{record}/edit'),
        ];
    }
}