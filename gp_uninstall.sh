#!/bin/bash

# Check if running as root, if not re-execute with sudo
if [ "$(id -u)" != "0" ]; then
    echo "This script requires root privileges. Re-executing with sudo..."
    exec sudo "$0" "$@"
fi

# Determine Package Manager
pkg_mgr_type="undefined"
if which apt-get >/dev/null 2>&1; then
    pkg_mgr_type="apt-get"
elif which dnf >/dev/null 2>&1; then
    pkg_mgr_type="dnf"
elif which yum >/dev/null 2>&1; then
    pkg_mgr_type="yum"
else
    echo "Error: gp_uninstall.sh: Unable to determine package manager type"
    exit 1
fi

uninstall_success=true

if [ $pkg_mgr_type == "apt-get" ]; then
    # Uninstall GlobalProtect Debian Package
    if ! apt-get -y remove globalprotect; then
        uninstall_success=false
    fi
elif [ $pkg_mgr_type == "dnf" ]; then
    # Check GP package installed
    dnf_output=$(dnf list --installed | grep GlobalProtect)
    if [[ $dnf_output == *"GlobalProtect_rpm_aarch64"* ]]; then
        echo "GlobalProtect: aarch64 detected. Uninstalling..."
        if ! dnf -y remove GlobalProtect_rpm_aarch64; then
            uninstall_success=false
        fi
    elif [[ $dnf_output == *"GlobalProtect_rpm_arm"* ]]; then
        echo "GlobalProtect: ARM32 detected. Uninstalling..."
        if ! dnf -y remove GlobalProtect_rpm_arm; then
            uninstall_success=false
        fi
    elif [[ $dnf_output == *"GlobalProtect_UI_rpm"* ]]; then
        echo "GlobalProtect: UI detected. Uninstalling..."
        if ! dnf -y remove GlobalProtect_UI_rpm; then
            uninstall_success=false
        else
            echo "GlobalProtect: UI detected. Uninstall Completed"
        fi
    elif [[ $dnf_output == *"GlobalProtect_rpm"* ]]; then
        echo "GlobalProtect: CLI Only detected. Uninstalling..."
        if ! dnf -y remove GlobalProtect_rpm; then
            uninstall_success=false
        fi
    fi
elif [ $pkg_mgr_type == "yum" ]; then
    # Check GP package installed
    yum_output=$(yum list installed | grep GlobalProtect)
    if [[ $yum_output == *"GlobalProtect_rpm_aarch64"* ]]; then
        echo "GlobalProtect: aarch64 detected. Uninstalling..."
        if ! yum -y remove GlobalProtect_rpm_aarch64; then
            uninstall_success=false
        fi
    elif [[ $yum_output == *"GlobalProtect_rpm_arm"* ]]; then
        echo "GlobalProtect: ARM32 detected. Uninstalling..."
        if ! yum -y remove GlobalProtect_rpm_arm; then
            uninstall_success=false
        fi
    elif [[ $yum_output == *"GlobalProtect_UI_rpm"* ]]; then
        echo "GlobalProtect: UI detected. Uninstalling..."
        if ! yum -y remove GlobalProtect_UI_rpm; then
            uninstall_success=false
        fi
    elif [[ $yum_output == *"GlobalProtect_rpm"* ]]; then
        echo "GlobalProtect: CLI Only detected. Uninstalling..."
        if ! yum -y remove GlobalProtect_rpm; then
            uninstall_success=false
        fi
    fi
fi

if [ "$uninstall_success" = true ]; then
    # Clean up gpd0 interface and NetworkManager configuration
    # This ensures the tunnel interface and all related configuration is fully removed
    # after uninstall so gpd0 no longer appears in nmcli, ip link, or resolvectl.

    # Delete NetworkManager connection for gpd0
    if which nmcli >/dev/null 2>&1; then
        echo "GlobalProtect: Removing NetworkManager connection for gpd0..."
        if nmcli connection delete gpd0 >/dev/null 2>&1; then
            echo "GlobalProtect: NetworkManager connection removed"
        fi
    fi

    # Remove NetworkManager unmanaged config file
    NM_CONF_FILE="/etc/NetworkManager/conf.d/99-globalprotect-unmanaged.conf"
    if [ -f "$NM_CONF_FILE" ]; then
        echo "GlobalProtect: Removing NetworkManager unmanaged config for gpd0..."
        if rm -f "$NM_CONF_FILE" 2>/dev/null; then
            echo "GlobalProtect: NetworkManager config removed"
            nmcli general reload >/dev/null 2>&1 || systemctl reload NetworkManager >/dev/null 2>&1 || true
        else
            echo "GlobalProtect: Warning - Failed to remove NetworkManager config (this is OK, manual cleanup may be needed)"
        fi
    fi

    # Clean up systemd-resolved DNS settings for gpd0
    if which resolvectl >/dev/null 2>&1; then
        echo "GlobalProtect: Reverting systemd-resolved DNS settings for gpd0..."
        if resolvectl revert gpd0 >/dev/null 2>&1; then
            echo "GlobalProtect: DNS settings reverted"
        fi
    elif which systemd-resolve >/dev/null 2>&1; then
        echo "GlobalProtect: Reverting systemd-resolved DNS settings for gpd0..."
        if systemd-resolve -i gpd0 --revert >/dev/null 2>&1; then
            echo "GlobalProtect: DNS settings reverted"
        fi
    fi

    # Delete the gpd0 interface if it still exists
    if ip link show gpd0 >/dev/null 2>&1; then
        echo "GlobalProtect: Deleting gpd0 interface..."
        if ip link delete gpd0 2>/dev/null; then
            echo "GlobalProtect: gpd0 interface deleted"
        else
            echo "GlobalProtect: Warning - Failed to delete gpd0 interface (may require manual cleanup)"
        fi
    fi

    echo "GlobalProtect: Uninstall complete"
else
    echo "GlobalProtect: Uninstall failed - insufficient privileges or package manager error"
    exit 1
fi
