package ru.nsuem.warehouse;

/** Роль пользователя, определяемая по членству в групповых ролях СУБД. */
public enum Role {
    ADMIN("Администратор"),
    OPERATOR("Оператор склада"),
    GUEST("Гость");

    private final String title;

    Role(String title) {
        this.title = title;
    }

    public String title() {
        return title;
    }
}
