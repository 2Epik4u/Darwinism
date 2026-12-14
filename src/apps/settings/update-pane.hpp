// The Software Update pane: checks system package updates (checkupdates / pacman) and opens App Store.

#pragma once

#include <QWidget>

class Choices;
class QLabel;
class QListWidget;
class QProcess;
class QPushButton;

class UpdatePane : public QWidget
{
    Q_OBJECT

  public:
    UpdatePane(Choices& choices, QWidget* parent = nullptr);

  protected:
    void showEvent(QShowEvent* event) override;

  private:
    void checkUpdates();

    QLabel* status_label = nullptr;
    QListWidget* updates_list = nullptr;
    QPushButton* check_button = nullptr;
    QPushButton* update_button = nullptr;
    QProcess* checker = nullptr;
};
