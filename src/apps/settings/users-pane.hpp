// The Users & Groups pane: current user info, avatar (~/.face), password, and login items.

#pragma once

#include <QWidget>

class Choices;
class QLabel;

class UsersPane : public QWidget
{
    Q_OBJECT

  public:
    UsersPane(Choices& choices, QWidget* parent = nullptr);

  private:
    void refreshAvatar();

    QLabel* avatar_label = nullptr;
};
