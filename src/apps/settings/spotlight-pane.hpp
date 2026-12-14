// The Spotlight pane: search categories and excluded folders.

#pragma once

#include <QWidget>

class Choices;
class QCheckBox;
class QListWidget;

class SpotlightPane : public QWidget
{
    Q_OBJECT

  public:
    SpotlightPane(Choices& choices, QWidget* parent = nullptr);

  private:
    void saveCategories();
    void saveExcludes();

    Choices& choices;
    QList<QCheckBox*> cat_boxes;
    QListWidget* exclude_list = nullptr;
    bool loading = false;
};
