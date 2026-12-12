package ru.nsuem.warehouse;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JDialog;
import javax.swing.JLabel;
import javax.swing.JPanel;
import javax.swing.JPasswordField;
import javax.swing.JTextField;
import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.Frame;
import java.awt.GridBagConstraints;
import java.awt.GridBagLayout;
import java.awt.Insets;
import java.sql.SQLException;

/** Форма входа: проверка учётных данных выполняется подключением к СУБД. */
public class LoginDialog extends JDialog {

    private final JTextField userField = new JTextField(18);
    private final JPasswordField passField = new JPasswordField(18);
    private final JLabel status = new JLabel(" ");
    private boolean ok;

    public LoginDialog(Frame owner) {
        super(owner, "Учёт складских запасов - вход", true);
        JPanel form = new JPanel(new GridBagLayout());
        form.setBorder(BorderFactory.createEmptyBorder(16, 16, 8, 16));
        GridBagConstraints g = new GridBagConstraints();
        g.insets = new Insets(4, 4, 4, 4);
        g.anchor = GridBagConstraints.WEST;

        g.gridx = 0; g.gridy = 0;
        form.add(new JLabel("Пользователь:"), g);
        g.gridx = 1;
        form.add(userField, g);
        g.gridx = 0; g.gridy = 1;
        form.add(new JLabel("Пароль:"), g);
        g.gridx = 1;
        form.add(passField, g);
        g.gridx = 0; g.gridy = 2; g.gridwidth = 2;
        form.add(new JLabel("<html><small>База: " + Db.url() + "</small></html>"), g);
        g.gridy = 3;
        status.setForeground(java.awt.Color.RED);
        form.add(status, g);

        JButton login = new JButton("Войти");
        JButton cancel = new JButton("Отмена");
        login.addActionListener(e -> tryLogin());
        cancel.addActionListener(e -> dispose());
        getRootPane().setDefaultButton(login);

        JPanel buttons = new JPanel(new FlowLayout(FlowLayout.RIGHT));
        buttons.add(login);
        buttons.add(cancel);

        setLayout(new BorderLayout());
        add(form, BorderLayout.CENTER);
        add(buttons, BorderLayout.SOUTH);
        pack();
        setResizable(false);
        setLocationRelativeTo(owner);
    }

    private void tryLogin() {
        String login = userField.getText().trim();
        if (login.isEmpty()) {
            status.setText("Введите имя пользователя");
            return;
        }
        try {
            Db.connect(login, passField.getPassword());
            ok = true;
            dispose();
        } catch (SQLException ex) {
            status.setText("<html>" + Util.message(ex).replace("<", "&lt;") + "</html>");
            passField.setText("");
        }
    }

    /** @return true, если вход выполнен */
    public boolean showDialog() {
        setVisible(true);
        return ok;
    }
}
