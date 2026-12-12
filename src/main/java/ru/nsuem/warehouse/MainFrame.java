package ru.nsuem.warehouse;

import javax.swing.BorderFactory;
import javax.swing.JFrame;
import javax.swing.JLabel;
import javax.swing.JMenu;
import javax.swing.JMenuBar;
import javax.swing.JMenuItem;
import javax.swing.JPanel;
import javax.swing.JOptionPane;
import java.awt.BorderLayout;
import java.awt.CardLayout;
import java.awt.event.WindowAdapter;
import java.awt.event.WindowEvent;
import java.sql.SQLException;

/** Главное окно: меню, рабочая область и строка состояния. Доступные пункты зависят от роли. */
public class MainFrame extends JFrame {

    private final CardLayout cards = new CardLayout();
    private final JPanel content = new JPanel(cards);
    private final Role role = Db.role();
    private int cardCounter;

    public MainFrame() {
        super("Учёт складских запасов");
        setDefaultCloseOperation(DO_NOTHING_ON_CLOSE);
        addWindowListener(new WindowAdapter() {
            @Override
            public void windowClosing(WindowEvent e) {
                exit();
            }
        });
        setJMenuBar(buildMenu());

        JLabel hello = new JLabel("<html><div style='text-align:center'><h1>Учёт складских запасов</h1>"
                + "Выберите пункт меню</div></html>", JLabel.CENTER);
        content.add(hello, "home");

        JLabel status = new JLabel(" Пользователь: " + Db.user() + "   Роль: " + role.title());
        status.setBorder(BorderFactory.createEtchedBorder());
        setLayout(new BorderLayout());
        add(content, BorderLayout.CENTER);
        add(status, BorderLayout.SOUTH);

        setSize(1000, 620);
        setLocationRelativeTo(null);
    }

    private JMenuBar buildMenu() {
        JMenuBar bar = new JMenuBar();
        boolean admin = role == Role.ADMIN;
        boolean operator = role == Role.OPERATOR;
        boolean guest = role == Role.GUEST;

        JMenu file = new JMenu("Файл");
        JMenuItem relogin = new JMenuItem("Сменить пользователя");
        relogin.addActionListener(e -> {
            dispose();
            Db.close();
            Main.start();
        });
        JMenuItem exit = new JMenuItem("Выход");
        exit.addActionListener(e -> exit());
        file.add(relogin);
        file.addSeparator();
        file.add(exit);
        bar.add(file);

        JMenu refs = new JMenu("Справочники");
        JMenuItem products = new JMenuItem("Товары");
        products.addActionListener(e -> show(new ProductsPanel(admin)));
        JMenuItem categories = new JMenuItem("Категории");
        categories.addActionListener(e -> show(new CrudPanel("Категории",
                "SELECT id, name AS \"Название\" FROM categories ORDER BY name",
                "INSERT INTO categories (name) VALUES (?)",
                "UPDATE categories SET name = ? WHERE id = ?",
                "DELETE FROM categories WHERE id = ?",
                new String[]{"Название"}, admin, admin)));
        refs.add(products);
        refs.add(categories);
        if (!guest) {
            JMenuItem suppliers = new JMenuItem("Поставщики");
            suppliers.addActionListener(e -> show(new CrudPanel("Поставщики",
                    "SELECT id, name AS \"Название\", phone AS \"Телефон\", email AS \"E-mail\" FROM suppliers ORDER BY name",
                    "INSERT INTO suppliers (name, phone, email) VALUES (?, ?, ?)",
                    "UPDATE suppliers SET name = ?, phone = ?, email = ? WHERE id = ?",
                    "DELETE FROM suppliers WHERE id = ?",
                    new String[]{"Название", "Телефон", "E-mail"}, true, admin)));
            refs.add(suppliers);
        }
        bar.add(refs);

        if (admin || operator) {
            JMenu ops = new JMenu("Операции");
            JMenuItem move = new JMenuItem("Оформить приход / расход...");
            move.addActionListener(e -> openMovement());
            ops.add(move);
            bar.add(ops);
        }

        JMenu rep = new JMenu("Отчёты");
        String[] names = {"Остатки на складе", "Сводка по категориям", "Товары ниже минимального остатка",
                "Движения за период", "Оборот по поставщикам за период"};
        boolean[] guestOk = {true, true, true, false, false};
        for (int i = 0; i < names.length; i++) {
            if (guest && !guestOk[i]) {
                continue;
            }
            final int index = i;
            JMenuItem item = new JMenuItem(names[i]);
            item.addActionListener(e -> show(new ReportsPanel(guest, index)));
            rep.add(item);
        }
        bar.add(rep);

        JMenu help = new JMenu("Справка");
        JMenuItem about = new JMenuItem("О программе");
        about.addActionListener(e -> JOptionPane.showMessageDialog(this,
                "Учёт складских запасов\nУчебная практика ПМ.11\nБаза данных: PostgreSQL", "О программе",
                JOptionPane.INFORMATION_MESSAGE));
        help.add(about);
        bar.add(help);
        return bar;
    }

    private void show(JPanel panel) {
        String name = "card" + (cardCounter++);
        content.add(panel, name);
        cards.show(content, name);
        // освобождаем ранее открытые панели
        if (content.getComponentCount() > 6) {
            content.remove(1);
        }
    }

    private void openMovement() {
        try {
            new MovementDialog(this, () -> { }).setVisible(true);
        } catch (SQLException ex) {
            Util.showError(this, ex);
        }
    }

    private void exit() {
        Db.close();
        dispose();
        System.exit(0);
    }
}
