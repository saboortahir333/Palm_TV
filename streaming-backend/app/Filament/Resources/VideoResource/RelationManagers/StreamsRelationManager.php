<?php

namespace App\Filament\Resources\VideoResource\RelationManagers;

use Filament\Forms;
use Filament\Forms\Form;
use Filament\Resources\RelationManagers\RelationManager;
use Filament\Tables;
use Filament\Tables\Table;

class StreamsRelationManager extends RelationManager
{
    protected static string $relationship = 'streams';

    public function form(Form $form): Form
    {
        return $form
            ->schema([
                Forms\Components\TextInput::make('url')
                    ->label('Stream URL')
                    ->required()
                    ->maxLength(2048)
                    ->helperText('Full https:// URL or a path under storage/'),

                Forms\Components\TextInput::make('resolution')
                    ->label('Resolution')
                    ->default('Auto')
                    ->maxLength(50),

                Forms\Components\TextInput::make('priority')
                    ->label('Priority (1 = preferred)')
                    ->numeric()
                    ->default(1)
                    ->required(),
            ]);
    }

    public function table(Table $table): Table
    {
        return $table
            ->recordTitleAttribute('url')
            ->columns([
                Tables\Columns\TextColumn::make('url')
                    ->label('Stream URL')
                    ->limit(60)
                    ->searchable(),
                Tables\Columns\TextColumn::make('resolution'),
                Tables\Columns\TextColumn::make('priority')
                    ->sortable(),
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
