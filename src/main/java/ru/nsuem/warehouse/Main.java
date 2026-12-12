package ru.nsuem.warehouse;

import javax.swing.SwingUtilities;
import javax.swing.UIManager;

/** Точка входа клиентского приложения. */
public final class Main {

    private Main() {
    }

    public static void main(String[] args) {
        try {
            UIManager.setLookAndFeel(UIManager.getSystemLookAndFeelClassName());
        } catch (Exception ignored) {
            // используется стандартный вид
        }
        SwingUtilities.invokeLater(Main::start);
    }

    /** Показывает форму входа и при успехе открывает главное окно. */
    public static void start() {
        LoginDialog login = new LoginDialog(null);
        if (login.showDialog()) {
            new MainFrame().setVisible(true);
        } else {
            System.exit(0);
        }
    }
}
