package ru.nsuem.warehouse;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;

/**
 * Подключение к базе данных. Приложение подключается под учётной записью самого пользователя,
 * поэтому все права проверяет СУБД (роли wh_admin, wh_operator, wh_guest).
 */
public final class Db {

    private static Connection connection;
    private static String user;
    private static Role role;

    private Db() {
    }

    /** Адрес базы: свойство warehouse.url, переменная WAREHOUSE_URL или значение по умолчанию. */
    public static String url() {
        String u = System.getProperty("warehouse.url");
        if (u == null || u.isBlank()) {
            u = System.getenv("WAREHOUSE_URL");
        }
        return (u == null || u.isBlank()) ? "jdbc:postgresql://localhost:5432/warehouse_db" : u;
    }

    public static void connect(String login, char[] password) throws SQLException {
        close();
        Connection c = DriverManager.getConnection(url(), login, new String(password));
        try {
            role = detectRole(c);
        } catch (SQLException e) {
            c.close();
            throw e;
        }
        connection = c;
        user = login;
    }

    private static Role detectRole(Connection c) throws SQLException {
        String sql = "SELECT pg_has_role(current_user, 'wh_admin', 'member'), "
                + "pg_has_role(current_user, 'wh_operator', 'member'), "
                + "pg_has_role(current_user, 'wh_guest', 'member')";
        try (PreparedStatement ps = c.prepareStatement(sql); ResultSet rs = ps.executeQuery()) {
            rs.next();
            if (rs.getBoolean(1)) {
                return Role.ADMIN;
            }
            if (rs.getBoolean(2)) {
                return Role.OPERATOR;
            }
            if (rs.getBoolean(3)) {
                return Role.GUEST;
            }
        }
        throw new SQLException("Пользователь не входит ни в одну из ролей склада");
    }

    public static Connection get() {
        return connection;
    }

    public static String user() {
        return user;
    }

    public static Role role() {
        return role;
    }

    public static void close() {
        if (connection != null) {
            try {
                connection.close();
            } catch (SQLException ignored) {
                // соединение уже закрыто
            }
        }
        connection = null;
        user = null;
        role = null;
    }
}
